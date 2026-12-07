#!/usr/bin/env python3
"""Validate app identity and record the exact locally built package bytes."""
import argparse
from dataclasses import dataclass
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import stat
import struct
import subprocess
import tempfile
import unicodedata
import zipfile


VERSION = re.compile(r"[0-9]+(?:\.[0-9]+){0,2}\Z")
_MAX_APPLEDOUBLE_BYTES = 10 * 1024 * 1024


@dataclass(frozen=True)
class _BundleEntry:
    kind: int
    mode: int
    size: int
    digest: str = ""


def _archive_name(name):
    if not name or "\\" in name or ":" in name or "\0" in name:
        raise ValueError("Package ZIP has an unsafe path")
    name = name.removesuffix("/")
    if any(part in ("", ".", "..") for part in name.split("/")):
        raise ValueError("Package ZIP has an unsafe path")
    return name


def _path_alias(name):
    return unicodedata.normalize("NFD", name).casefold()


def _bundle_inventory(app):
    app = Path(app)
    if not stat.S_ISDIR(app.lstat().st_mode):
        raise ValueError("The staged bundle must be a directory")
    root = app.resolve(strict=True)
    entries, aliases, directory_links = {}, set(), {}

    def visit(path, name):
        _archive_name(name)
        alias = _path_alias(name)
        if alias in aliases:
            raise ValueError("The staged bundle has colliding paths")
        aliases.add(alias)
        observed = path.lstat()
        kind = stat.S_IFMT(observed.st_mode)
        if kind == stat.S_IFREG:
            entry = _BundleEntry(kind, observed.st_mode & 0o7111, observed.st_size, sha256(path))
        elif kind == stat.S_IFDIR:
            entry = _BundleEntry(kind, observed.st_mode & 0o7111, 0)
        elif kind == stat.S_IFLNK:
            target = os.readlink(path)
            if os.path.isabs(target) or "\\" in target or ":" in target:
                raise ValueError("The staged bundle has an unsafe symbolic link")
            try:
                resolved = path.resolve(strict=True)
                relative = resolved.relative_to(root)
            except (OSError, RuntimeError, ValueError) as error:
                raise ValueError("The staged bundle has an invalid symbolic link") from error
            encoded = os.fsencode(target)
            entry = _BundleEntry(kind, observed.st_mode & 0o7111, len(encoded), hashlib.sha256(encoded).hexdigest())
            if resolved.is_dir():
                directory_links[name] = "ClearCapture.app" + ("/" + relative.as_posix() if relative.parts else "")
        else:
            raise ValueError("The staged bundle has an unsupported file type")
        entries[name] = entry
        if kind == stat.S_IFDIR:
            for child in sorted(path.iterdir()):
                visit(child, name + "/" + child.name)

    visit(app, "ClearCapture.app")
    children = {name: [] for name, item in entries.items() if item.kind == stat.S_IFDIR}
    for name, item in entries.items():
        parent = name.rpartition("/")[0]
        if parent and (item.kind == stat.S_IFDIR or name in directory_links):
            children[parent].append(directory_links.get(name, name))
    visiting, visited = set(), set()

    def check_directory(name):
        if name in visiting:
            raise ValueError("The staged bundle has cyclic directory links")
        if name in visited:
            return
        visiting.add(name)
        for child in children[name]:
            check_directory(child)
        visiting.remove(name)
        visited.add(name)

    check_directory("ClearCapture.app")
    return entries


def _zip_kind(member):
    if member.orig_filename != member.filename or member.flag_bits & 0x2041:
        raise ValueError("Package ZIP has a truncated name or encrypted entry")
    if member.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED, zipfile.ZIP_BZIP2, zipfile.ZIP_LZMA):
        raise ValueError("Package ZIP uses unsupported compression")
    mode = member.external_attr >> 16 if member.create_system in (3, 19) else 0
    kind = stat.S_IFMT(mode)
    if kind == 0:
        kind = stat.S_IFDIR if member.is_dir() else stat.S_IFREG
    if kind not in (stat.S_IFREG, stat.S_IFDIR, stat.S_IFLNK):
        raise ValueError("Package ZIP has an unsupported file type")
    if (kind == stat.S_IFDIR) != member.is_dir() or (member.external_attr & 0x10 and kind != stat.S_IFDIR):
        raise ValueError("Package ZIP has inconsistent directory metadata")
    if kind == stat.S_IFDIR and member.file_size != 0:
        raise ValueError("Package ZIP has a nonempty directory record")
    remaining = member.extra
    while remaining:
        if len(remaining) < 4:
            raise ValueError("Package ZIP has a truncated extra field")
        field, size = struct.unpack_from("<HH", remaining)
        if size > len(remaining) - 4:
            raise ValueError("Package ZIP has a truncated extra field")
        if field == 0x7075:
            try:
                unicode_name = remaining[9:4 + size].decode("utf-8")
            except UnicodeDecodeError as error:
                raise ValueError("Package ZIP has an invalid Unicode path") from error
            if size < 5 or remaining[4] != 1 or unicode_name != member.filename:
                raise ValueError("Package ZIP has a conflicting Unicode path")
        remaining = remaining[4 + size:]
    return kind, mode & 0o7111


def _zip_digest(archive, member, expected_size):
    digest, total = hashlib.sha256(), 0
    with archive.open(member) as handle:
        while chunk := handle.read(128 * 1024):
            total += len(chunk)
            if total > expected_size:
                raise ValueError("Package ZIP exceeds the staged file size")
            digest.update(chunk)
    if total != expected_size:
        raise ValueError("Package ZIP has a truncated file")
    return digest.hexdigest()


def _verify_appledouble(archive, member):
    with archive.open(member) as handle:
        header = handle.read(26)
        if len(header) != 26:
            raise ValueError("Package ZIP has a truncated AppleDouble header")
        magic, version, _, count = struct.unpack(">II16sH", header)
        table_end = 26 + count * 12
        if magic != 0x00051607 or version != 0x00020000 or not count or table_end > member.file_size:
            raise ValueError("Package ZIP has an invalid AppleDouble header")
        table = handle.read(count * 12)
        if len(table) != count * 12:
            raise ValueError("Package ZIP has a truncated AppleDouble table")
        identifiers, ranges = set(), []
        for identifier, offset, length in struct.iter_unpack(">III", table):
            if identifier in (0, 1) or identifier in identifiers or offset < table_end or offset + length > member.file_size:
                raise ValueError("Package ZIP has an invalid AppleDouble descriptor")
            identifiers.add(identifier)
            if length:
                ranges.append((offset, offset + length))
        end = table_end
        for start, next_end in sorted(ranges):
            if start < end:
                raise ValueError("Package ZIP has overlapping AppleDouble entries")
            end = next_end
        total = table_end
        while chunk := handle.read(128 * 1024):
            total += len(chunk)
            if total > member.file_size:
                raise ValueError("Package ZIP exceeds the AppleDouble size")
        if total != member.file_size:
            raise ValueError("Package ZIP has truncated AppleDouble data")


def read_metadata(path):
    with Path(path).open("rb") as handle:
        info = plistlib.load(handle)
    if not isinstance(info, dict):
        raise ValueError("Bundle metadata must be a property-list dictionary")
    expected = {"CFBundleExecutable": "ClearCapture", "CFBundleIdentifier": "com.seankrux.ClearCapture",
                "CFBundlePackageType": "APPL", "NSPrincipalClass": "NSApplication"}
    if any(info.get(key) != value for key, value in expected.items()):
        raise ValueError("Unexpected ClearCapture bundle identity")
    result = {}
    for output, key in [("version", "CFBundleShortVersionString"), ("build", "CFBundleVersion"),
                        ("minimumMacOS", "LSMinimumSystemVersion")]:
        value = info.get(key)
        if not isinstance(value, str) or len(value) > 32 or not VERSION.fullmatch(value):
            raise ValueError("Invalid bundle field: " + key)
        result[output] = value
    result["bundleIdentifier"] = info["CFBundleIdentifier"]
    minimum = tuple(int(part) for part in result["minimumMacOS"].split("."))
    if minimum < (14,):
        raise ValueError("ClearCapture requires a minimum macOS version of 14 or later")
    return result


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(128 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inspect_native(app):
    binary = app / "Contents/MacOS/ClearCapture"
    if not binary.is_file() or binary.is_symlink() or not os.access(binary, os.X_OK):
        raise ValueError("The app has no executable ClearCapture binary")
    architectures = subprocess.run(["/usr/bin/lipo", "-archs", str(binary)], check=True,
                                    text=True, capture_output=True).stdout.split()
    if not architectures or len(set(architectures)) != len(architectures) or not set(architectures) <= {"arm64", "x86_64"}:
        raise ValueError("Unsupported or unverified binary architecture")
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(app)],
                   check=True, capture_output=True)
    details = subprocess.run(["/usr/bin/codesign", "-d", "--verbose=4", str(app)],
                             check=True, text=True, capture_output=True)
    lines = (details.stdout + "\n" + details.stderr).splitlines()
    kind = "ad-hoc" if "Signature=adhoc" in lines else "signed"
    if any(line.startswith("Authority=Developer ID Application:") for line in lines):
        kind = "developer-id"
    runtime = any(line.startswith("CodeDirectory ") and "runtime" in line for line in lines)
    return {"architectures": sorted(architectures), "signing": kind,
            "hardenedRuntime": runtime, "notarization": "not_checked"}


def verify_zip(path, app):
    expected = _bundle_inventory(app)
    with zipfile.ZipFile(path) as archive:
        payload, metadata, metadata_directories, aliases, targets = {}, [], {}, set(), set()
        for member in archive.infolist():
            name = _archive_name(member.filename)
            alias = _path_alias(name)
            if alias in aliases:
                raise ValueError("Package ZIP has duplicate or colliding paths")
            aliases.add(alias)
            kind, mode = _zip_kind(member)
            if name in expected:
                staged = expected[name]
                if kind != staged.kind or mode != staged.mode or member.file_size != staged.size:
                    raise ValueError("Package ZIP differs from the staged file type, mode or size")
                payload[name] = member
            elif name.startswith("__MACOSX/") or name == "__MACOSX" or name.rsplit("/", 1)[-1].startswith("._"):
                if kind == stat.S_IFDIR and (name.startswith("__MACOSX/") or name == "__MACOSX"):
                    metadata_directories[name] = member
                    continue
                paired = name.removeprefix("__MACOSX/")
                parent, _, basename = paired.rpartition("/")
                target = (parent + "/" if parent else "") + basename.removeprefix("._")
                if not basename.startswith("._") or len(basename) <= 2 or target not in expected or target in targets:
                    raise ValueError("Package ZIP has orphan or duplicate AppleDouble metadata")
                if kind != stat.S_IFREG or not 26 <= member.file_size <= _MAX_APPLEDOUBLE_BYTES:
                    raise ValueError("Package ZIP has invalid AppleDouble type or size")
                targets.add(target)
                metadata.append((name, member))
            else:
                raise ValueError("Package ZIP has unexpected bundle content")
        parents = {name.rpartition("/")[0] for name in expected}
        required = {name for name, item in expected.items() if item.kind != stat.S_IFDIR or name not in parents}
        if not required <= payload.keys():
            raise ValueError("Package ZIP has missing bundle content")
        allowed_metadata_directories = set()
        for name, _ in metadata:
            parent = name.rpartition("/")[0]
            while parent.startswith("__MACOSX"):
                allowed_metadata_directories.add(parent)
                parent = parent.rpartition("/")[0]
        if not metadata_directories.keys() <= allowed_metadata_directories:
            raise ValueError("Package ZIP has unrelated metadata directories")
        for name, member in payload.items():
            staged = expected[name]
            digest = _zip_digest(archive, member, staged.size)
            if staged.kind != stat.S_IFDIR and digest != staged.digest:
                raise ValueError("Package ZIP differs from the verified app bundle")
        for _, member in metadata:
            _verify_appledouble(archive, member)
        for member in metadata_directories.values():
            _zip_digest(archive, member, 0)


def write_checked(path, data):
    path = Path(path)
    fd, temporary = tempfile.mkstemp(prefix=".clearcapture-metadata-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
        if path.read_bytes() != data:
            raise OSError("Package metadata read-back failed")
    finally:
        Path(temporary).unlink(missing_ok=True)


def source_metadata(directory):
    try:
        revision = subprocess.run(["git", "rev-parse", "HEAD"], cwd=directory,
                                  text=True, capture_output=True)
        changes = subprocess.run(["git", "status", "--porcelain"], cwd=directory,
                                 text=True, capture_output=True)
    except FileNotFoundError:
        return {"sourceCommit": None, "sourceDirty": True, "sourceStatus": "git-unavailable"}
    verified = revision.returncode == 0 and changes.returncode == 0
    dirty = bool(changes.stdout.strip()) or not verified
    return {"sourceCommit": revision.stdout.strip() if revision.returncode == 0 else None,
            "sourceDirty": dirty,
            "sourceStatus": ("dirty" if dirty else "clean") if verified else "unverified"}


def create_manifest(app, destination, configuration):
    app, destination = Path(app), Path(destination)
    metadata = read_metadata(app / "Contents/Info.plist")
    metadata.update(inspect_native(app))
    metadata["configuration"] = configuration
    metadata.update(source_metadata(destination.parent))
    assets = []
    for suffix in ["-macos.zip", ".dmg"]:
        name = "ClearCapture-" + metadata["version"] + suffix
        path = destination / name
        if not path.is_file() or path.is_symlink() or path.stat().st_size == 0:
            raise ValueError("Missing or invalid package: " + name)
        if suffix.endswith(".zip"):
            verify_zip(path, app)
        else:
            with path.open("rb") as handle:
                if handle.seek(0, os.SEEK_END) < 512:
                    raise ValueError("Package is not a UDIF disk image: " + name)
                handle.seek(-512, os.SEEK_END)
                if handle.read(4) != b"koly":
                    raise ValueError("Package is not a UDIF disk image: " + name)
        assets.append({"filename": name, "bytes": path.stat().st_size, "sha256": sha256(path)})
    metadata["assets"] = assets
    manifest = json.dumps(metadata, indent=2, sort_keys=True).encode() + b"\n"
    write_checked(destination / "package-manifest.json", manifest)
    checksums = "".join(f"{item['sha256']}  {item['filename']}\n" for item in assets)
    checksums += hashlib.sha256(manifest).hexdigest() + "  package-manifest.json\n"
    write_checked(destination / "SHA256SUMS.txt", checksums.encode())
    return metadata


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    version = commands.add_parser("version")
    version.add_argument("--plist", required=True, type=Path)
    manifest = commands.add_parser("manifest")
    manifest.add_argument("--app", required=True, type=Path)
    manifest.add_argument("--dist", required=True, type=Path)
    manifest.add_argument("--configuration", required=True, choices=["debug", "release"])
    args = parser.parse_args()
    try:
        if args.command == "version":
            print(read_metadata(args.plist)["version"])
        else:
            print(json.dumps(create_manifest(args.app, args.dist, args.configuration), indent=2))
    except (OSError, ValueError, plistlib.InvalidFileException, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        parser.exit(1, "Package validation failed: " + str(error) + "\n")


if __name__ == "__main__":
    main()
