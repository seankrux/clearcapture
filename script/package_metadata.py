#!/usr/bin/env python3
"""Validate app identity and record the exact locally built package bytes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import zipfile


VERSION = re.compile(r"[0-9]+(?:\.[0-9]+){0,2}\Z")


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
    with zipfile.ZipFile(path) as archive:
        if archive.testzip() is not None:
            raise ValueError("Package ZIP has corrupt entries")
        for relative in ["Contents/Info.plist", "Contents/MacOS/ClearCapture"]:
            name = "ClearCapture.app/" + relative
            if archive.namelist().count(name) != 1:
                raise ValueError("Package ZIP has a missing or duplicate app file")
            digest = hashlib.sha256()
            with archive.open(name) as handle:
                for chunk in iter(lambda: handle.read(128 * 1024), b""):
                    digest.update(chunk)
            if digest.hexdigest() != sha256(app / relative):
                raise ValueError("Package ZIP differs from the verified app bundle")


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
