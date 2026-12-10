import binascii
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import shutil
import stat
import struct
import subprocess
import tempfile
import unittest
import warnings
import zipfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("package_metadata", ROOT / "script/package_metadata.py")
METADATA = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(METADATA)


class PackagingContractTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="ClearCapture test ")
        self.root = Path(self.temporary.name)
        self.app = self.root / "dist/ClearCapture.app"
        self.info = self.app / "Contents/Info.plist"
        self.info.parent.mkdir(parents=True)
        self.plist = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
        self.plist["CFBundleShortVersionString"] = "2.4.6"
        self.info.write_bytes(plistlib.dumps(self.plist))
        self.binary = self.app / "Contents/MacOS/ClearCapture"
        self.binary.parent.mkdir()
        self.binary.write_bytes(b"native executable fixture")

    def package_zip(self):
        path = self.app.parent / "ClearCapture-2.4.6-macos.zip"
        with zipfile.ZipFile(path, "w") as archive:
            for file in [self.info, self.binary]:
                archive.write(file, "ClearCapture.app/" + str(file.relative_to(self.app)))
        return path

    def complete_zip(self, directories=False):
        path = self.app.parent / "complete.zip"
        with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for item in [self.app, *sorted(self.app.rglob("*"))]:
                name = "ClearCapture.app" + ("/" + item.relative_to(self.app).as_posix() if item != self.app else "")
                if item.is_symlink():
                    self.add_member(archive, name, os.fsencode(os.readlink(item)), stat.S_IFLNK | 0o777)
                elif not item.is_dir() or directories or not any(item.iterdir()):
                    archive.write(item, name)
        return path

    @staticmethod
    def add_member(archive, name, data=b"", mode=stat.S_IFREG | 0o644, extra=b""):
        member = zipfile.ZipInfo(name)
        member.create_system = 3
        member.external_attr = mode << 16
        member.extra = extra
        archive.writestr(member, data)

    @staticmethod
    def appledouble(entries=((9, bytes(32)), (2, b""))):
        offset = 26 + 12 * len(entries)
        descriptors, payload = [], []
        for identifier, data in entries:
            descriptors.append(struct.pack(">III", identifier, offset, len(data)))
            payload.append(data)
            offset += len(data)
        return struct.pack(">II16sH", 0x00051607, 0x00020000, bytes(16), len(entries)) + b"".join(descriptors + payload)

    @staticmethod
    def corrupt_payload(path, name, at_end=False):
        with zipfile.ZipFile(path) as archive:
            member = archive.getinfo(name)
        data = bytearray(path.read_bytes())
        name_bytes, extra_bytes = struct.unpack_from("<HH", data, member.header_offset + 26)
        payload_offset = member.header_offset + 30 + name_bytes + extra_bytes
        if at_end:
            payload_offset += member.file_size - 1
        data[payload_offset] ^= 0xFF
        path.write_bytes(data)

    def tearDown(self):
        self.temporary.cleanup()

    def test_version_comes_from_actual_bundle(self):
        self.assertEqual(METADATA.read_metadata(self.info)["version"], "2.4.6")
        result = subprocess.run(["python3", str(ROOT / "script/package_metadata.py"),
                                 "version", "--plist", str(self.info)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "2.4.6\n")

    def test_invalid_identity_and_filename_injection_are_rejected(self):
        for key, value in [("CFBundleIdentifier", "vendor.other.app"),
                           ("CFBundleExecutable", "../../other"),
                           ("CFBundleShortVersionString", "../escape"),
                           ("CFBundleShortVersionString", "1.2\nextra"),
                           ("CFBundleVersion", "$(command)"),
                           ("LSMinimumSystemVersion", "13.0"),
                           ("LSMinimumSystemVersion", 14)]:
            with self.subTest(key=key, value=value):
                changed = dict(self.plist); changed[key] = value
                self.info.write_bytes(plistlib.dumps(changed))
                with self.assertRaises(ValueError):
                    METADATA.read_metadata(self.info)

    def test_manifest_binds_actual_artifact_bytes_and_build_metadata(self):
        destination = self.app.parent
        archive = self.package_zip()
        assets = {archive.name: archive.read_bytes(), "ClearCapture-2.4.6.dmg": b"dmg fixture"}
        (destination / "ClearCapture-2.4.6.dmg").write_bytes(assets["ClearCapture-2.4.6.dmg"])
        with patch.object(METADATA, "inspect_native", return_value={"architectures": ["arm64"],
                          "signing": "ad-hoc", "notarization": "not_checked"}):
            result = METADATA.create_manifest(self.app, destination, "release")
        self.assertEqual(result["version"], "2.4.6")
        self.assertEqual(result["configuration"], "release")
        self.assertEqual(result["architectures"], ["arm64"])
        self.assertEqual(result["notarization"], "not_checked")
        for item in result["assets"]:
            self.assertEqual(item["sha256"], hashlib.sha256(assets[item["filename"]]).hexdigest())
            self.assertEqual(item["bytes"], len(assets[item["filename"]]))
        self.assertEqual(json.loads((destination / "package-manifest.json").read_text()), result)
        for line in (destination / "SHA256SUMS.txt").read_text().splitlines():
            digest, name = line.split("  ")
            self.assertEqual(digest, hashlib.sha256((destination / name).read_bytes()).hexdigest())

    def test_missing_or_symlinked_artifact_does_not_publish_receipt(self):
        destination = self.app.parent
        self.package_zip()
        with patch.object(METADATA, "inspect_native", return_value={"architectures": ["arm64"], "signing": "ad-hoc"}):
            with self.assertRaises(ValueError):
                METADATA.create_manifest(self.app, destination, "release")
            self.assertFalse((destination / "package-manifest.json").exists())
            (destination / "ClearCapture-2.4.6.dmg").symlink_to(destination / "ClearCapture-2.4.6-macos.zip")
            with self.assertRaises(ValueError):
                METADATA.create_manifest(self.app, destination, "release")
            self.assertFalse((destination / "SHA256SUMS.txt").exists())

    @unittest.skipUnless(shutil.which("git"), "Git is required for source provenance fixtures")
    def test_package_provenance_reports_untracked_sources_when_git_hides_them(self):
        repository = self.root / "checkout"
        repository.mkdir()

        def git(*args):
            return subprocess.run(["git", *args], cwd=repository, check=True,
                                  text=True, capture_output=True).stdout.strip()

        git("init", "--quiet")
        git("config", "status.showUntrackedFiles", "no")
        (repository / ".gitignore").write_text("dist/\n")
        tracked = repository / "Tracked.swift"
        tracked.write_text("let tracked = 1\n")
        git("add", ".gitignore", "Tracked.swift")
        git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.test",
            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null",
            "commit", "-qm", "Initial checkout")
        revision = git("rev-parse", "HEAD")

        ignored = repository / "dist"
        ignored.mkdir()
        (ignored / "package-manifest.json").write_text("{}")
        self.assertEqual(METADATA.source_metadata(repository),
                         {"sourceCommit": revision, "sourceDirty": False, "sourceStatus": "clean"})

        dirty = {"sourceCommit": revision, "sourceDirty": True, "sourceStatus": "dirty"}
        tracked.write_text("let tracked = 2\n")
        self.assertEqual(METADATA.source_metadata(repository), dirty)
        tracked.write_text("let tracked = 1\n")

        sources = repository / "Sources"
        sources.mkdir()
        (sources / "Extra.swift").write_text("let untracked = 1\n")
        self.assertEqual(METADATA.source_metadata(repository), dirty)

    def test_missing_git_keeps_source_unverified_and_still_checks_packages(self):
        destination = self.app.parent
        self.package_zip()
        disk_image = destination / "ClearCapture-2.4.6.dmg"
        disk_image.write_bytes(b"dmg fixture")
        with patch.object(METADATA, "inspect_native", return_value={"architectures": ["arm64"], "signing": "ad-hoc"}), \
             patch.object(METADATA.subprocess, "run", side_effect=FileNotFoundError("git")):
            result = METADATA.create_manifest(self.app, destination, "release")
            self.assertIsNone(result["sourceCommit"])
            self.assertTrue(result["sourceDirty"])
            self.assertEqual(result["sourceStatus"], "git-unavailable")
            receipt = (destination / "package-manifest.json").read_bytes()
            disk_image.unlink()
            with self.assertRaisesRegex(ValueError, "Missing or invalid package"):
                METADATA.create_manifest(self.app, destination, "release")
            self.assertEqual((destination / "package-manifest.json").read_bytes(), receipt)

    def test_stale_or_corrupt_zip_cannot_match_current_app(self):
        path = self.package_zip()
        self.binary.write_bytes(b"different executable")
        with self.assertRaises(ValueError):
            METADATA.verify_zip(path, self.app)
        path.write_bytes(b"broken zip")
        with self.assertRaises(zipfile.BadZipFile):
            METADATA.verify_zip(path, self.app)

    def test_zip_requires_all_signed_bundle_files(self):
        seal = self.app / "Contents/_CodeSignature/CodeResources"
        seal.parent.mkdir()
        seal.write_bytes(b"verified stage seal")
        resource = self.app / "Contents/Resources/example.txt"
        resource.parent.mkdir()
        resource.write_bytes(b"original bundled resource")
        path = self.app.parent / "complete.zip"
        files = [self.info, self.binary, seal, resource]
        with zipfile.ZipFile(path, "w") as archive:
            for file in files:
                archive.write(file, "ClearCapture.app/" + str(file.relative_to(self.app)))
        METADATA.verify_zip(path, self.app)
        for changed in (seal, resource):
            for replacement in (None, b"x" * changed.stat().st_size):
                with self.subTest(file=changed.name, missing=replacement is None):
                    with zipfile.ZipFile(path, "w") as archive:
                        for file in files:
                            name = "ClearCapture.app/" + str(file.relative_to(self.app))
                            if file != changed:
                                archive.write(file, name)
                            elif replacement is not None:
                                archive.writestr(name, replacement)
                    with self.assertRaises(ValueError):
                        METADATA.verify_zip(path, self.app)

    def test_zip_preserves_the_executable_permission(self):
        self.binary.chmod(0o755)
        path = self.package_zip()
        METADATA.verify_zip(path, self.app)
        for mode in (0o100644, 0o104755, 0o102755, 0o101755):
            with self.subTest(mode=mode):
                with zipfile.ZipFile(path, "w") as archive:
                    archive.write(self.info, "ClearCapture.app/Contents/Info.plist")
                    self.add_member(archive, "ClearCapture.app/Contents/MacOS/ClearCapture", self.binary.read_bytes(), mode)
                with self.assertRaises(ValueError):
                    METADATA.verify_zip(path, self.app)

    def test_zip_preserves_empty_directories_and_accepts_ordinary_metadata(self):
        empty = self.app / "Contents/Resources/Empty"
        empty.mkdir(parents=True)
        for explicit_directories in (False, True):
            with self.subTest(explicit_directories=explicit_directories):
                path = self.complete_zip(directories=explicit_directories)
                with zipfile.ZipFile(path, "a") as archive:
                    archive.comment = b"native build receipt"
                METADATA.verify_zip(path, self.app)
        path = self.package_zip()
        with self.assertRaisesRegex(ValueError, "missing bundle"):
            METADATA.verify_zip(path, self.app)
        empty.rmdir()
        empty.parent.rmdir()
        path = self.app.parent / "extras.zip"
        with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_BZIP2) as archive:
            for file in (self.info, self.binary):
                member = zipfile.ZipInfo("ClearCapture.app/" + file.relative_to(self.app).as_posix(), (2024, 4, 5, 6, 7, 8))
                member.create_system = 19
                member.external_attr = file.stat().st_mode << 16
                member.compress_type = zipfile.ZIP_BZIP2
                member.extra = struct.pack("<HHBI", 0x5455, 5, 1, 1710000000)
                archive.writestr(member, file.read_bytes())
        METADATA.verify_zip(path, self.app)

    def test_zip_rejects_unexpected_duplicate_and_unsafe_paths_before_reading(self):
        names = ["ClearCapture.app/Contents/extra", "ClearCapture.app/Contents/Info.plist",
                 "ClearCapture.app/contents/Info.plist", "ClearCapture.app/./Contents/Info.plist",
                 "ClearCapture.app/Contents/../Info.plist", "ClearCapture.app//Contents/Info.plist",
                 "/ClearCapture.app/Contents/Info.plist", "C:/ClearCapture.app/Info.plist",
                 "ClearCapture.app\\Contents\\Info.plist", "ClearCapture.app/Contents/Info.plist\0alias"]
        for name in names:
            with self.subTest(name=name):
                path = self.package_zip()
                with warnings.catch_warnings(), zipfile.ZipFile(path, "a") as archive:
                    warnings.simplefilter("ignore", UserWarning)
                    self.add_member(archive, name, b"unexpected")
                with patch.object(zipfile.ZipFile, "open", side_effect=AssertionError("payload opened before structure validation")):
                    with self.assertRaises(ValueError):
                        METADATA.verify_zip(path, self.app)

    def test_zip_rejects_case_and_unicode_aliases_in_bundle_and_archive(self):
        resource = self.app / "Contents/Caf\u00e9.txt"
        resource.write_bytes(b"resource")
        path = self.complete_zip()
        with zipfile.ZipFile(path, "a") as archive:
            self.add_member(archive, "ClearCapture.app/Contents/Cafe\u0301.txt", b"resource")
        with self.assertRaisesRegex(ValueError, "colliding"):
            METADATA.verify_zip(path, self.app)
        decomposed_name = "Cafe\u0301.txt"
        resource.with_name(decomposed_name).write_bytes(b"second resource")
        staged_names = {entry.name for entry in resource.parent.iterdir()}
        if resource.name in staged_names and decomposed_name in staged_names:
            with self.assertRaisesRegex(ValueError, "staged bundle has colliding"):
                METADATA.verify_zip(path, self.app)

    def test_zip_rejects_type_substitution_and_inconsistent_directory_records(self):
        name = "ClearCapture.app/Contents/Info.plist"
        replacements = [(name, stat.S_IFLNK | 0o777, b"MacOS/ClearCapture"),
                        (name, stat.S_IFIFO | 0o644, self.info.read_bytes()),
                        (name, stat.S_IFDIR | 0o755, b""),
                        (name + "/", stat.S_IFREG | 0o644, b""),
                        ("ClearCapture.app/Contents/", stat.S_IFDIR | 0o755, b"payload")]
        for changed_name, mode, data in replacements:
            with self.subTest(name=changed_name, mode=mode):
                path = self.app.parent / "types.zip"
                with zipfile.ZipFile(path, "w") as archive:
                    archive.write(self.binary, "ClearCapture.app/Contents/MacOS/ClearCapture")
                    self.add_member(archive, changed_name, data, mode)
                with self.assertRaises(ValueError):
                    METADATA.verify_zip(path, self.app)

    def test_zip_checks_sizes_before_decompression_and_verifies_crc(self):
        path = self.package_zip()
        self.binary.write_bytes(b"changed size")
        with patch.object(zipfile.ZipFile, "open", side_effect=AssertionError("oversized payload opened")):
            with self.assertRaises(ValueError):
                METADATA.verify_zip(path, self.app)
        path = self.package_zip()
        self.corrupt_payload(path, "ClearCapture.app/Contents/MacOS/ClearCapture")
        with self.assertRaises(zipfile.BadZipFile):
            METADATA.verify_zip(path, self.app)

    def test_zip_rejects_encrypted_or_unsupported_entries_before_reading(self):
        for local_field, central_field, value in ((6, 8, 1), (8, 10, 99)):
            with self.subTest(value=value):
                path = self.package_zip()
                with zipfile.ZipFile(path) as archive:
                    central = archive.start_dir
                data = bytearray(path.read_bytes())
                struct.pack_into("<H", data, local_field, value)
                struct.pack_into("<H", data, central + central_field, value)
                path.write_bytes(data)
                with patch.object(zipfile.ZipFile, "open", side_effect=AssertionError("unsupported payload opened")):
                    with self.assertRaises(ValueError):
                        METADATA.verify_zip(path, self.app)

    def test_zip_accepts_matching_internal_links_and_rejects_changed_targets(self):
        link = self.app / "Contents/CurrentBinary"
        link.symlink_to("MacOS/ClearCapture")
        path = self.complete_zip()
        METADATA.verify_zip(path, self.app)
        with zipfile.ZipFile(path, "w") as archive:
            archive.write(self.info, "ClearCapture.app/Contents/Info.plist")
            archive.write(self.binary, "ClearCapture.app/Contents/MacOS/ClearCapture")
            self.add_member(archive, "ClearCapture.app/Contents/CurrentBinary", b"MacOS/OtherBinary_", stat.S_IFLNK | 0o777)
        with self.assertRaises(ValueError):
            METADATA.verify_zip(path, self.app)
        link.unlink()
        (self.app / "Contents/CurrentMacOS").symlink_to("MacOS", target_is_directory=True)
        path = self.complete_zip()
        METADATA.verify_zip(path, self.app)
        with zipfile.ZipFile(path, "a") as archive:
            self.add_member(archive, "ClearCapture.app/Contents/CurrentMacOS/injected", b"injected")
        with self.assertRaises(ValueError):
            METADATA.verify_zip(path, self.app)

    def test_zip_rejects_escaping_dangling_and_cyclic_staged_links(self):
        link = self.app / "Contents/Link"
        for target in (str(self.binary), "../../../outside", "missing", "Link", "."):
            with self.subTest(target=target):
                link.symlink_to(target)
                with self.assertRaises(ValueError):
                    METADATA.verify_zip(self.package_zip(), self.app)
                link.unlink()
        a, b = self.app / "Contents/A", self.app / "Contents/B"
        a.mkdir(); b.mkdir()
        (a / "Other").symlink_to("../B", target_is_directory=True)
        (b / "Other").symlink_to("../A", target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "cyclic directory"):
            METADATA.verify_zip(self.package_zip(), self.app)

    def test_zip_accepts_paired_inline_and_sequestered_appledouble(self):
        layouts = [("._ClearCapture.app", "ClearCapture.app/Contents/._Info.plist"),
                   ("__MACOSX/._ClearCapture.app", "__MACOSX/ClearCapture.app/Contents/._Info.plist")]
        for names in layouts:
            with self.subTest(names=names):
                path = self.package_zip()
                with zipfile.ZipFile(path, "a") as archive:
                    if names[0].startswith("__MACOSX/"):
                        for directory in ("__MACOSX/", "__MACOSX/ClearCapture.app/", "__MACOSX/ClearCapture.app/Contents/"):
                            self.add_member(archive, directory, mode=stat.S_IFDIR | 0o755)
                    for name in names:
                        self.add_member(archive, name, self.appledouble())
                METADATA.verify_zip(path, self.app)

    def test_zip_rejects_unpaired_duplicate_and_unrelated_metadata(self):
        invalid = [("__MACOSX/unrelated", self.appledouble(), stat.S_IFREG | 0o644),
                   ("__MACOSX/ClearCapture.app/._Missing", self.appledouble(), stat.S_IFREG | 0o644),
                   ("ClearCapture.app/Contents/._Info.plist", b"ordinary data", stat.S_IFREG | 0o644),
                   ("ClearCapture.app/Contents/._Info.plist", b"Info.plist", stat.S_IFLNK | 0o777),
                   ("__MACOSX/unused/", b"", stat.S_IFDIR | 0o755)]
        for name, data, mode in invalid:
            with self.subTest(name=name, mode=mode):
                path = self.package_zip()
                with zipfile.ZipFile(path, "a") as archive:
                    self.add_member(archive, name, data, mode)
                with self.assertRaises(ValueError):
                    METADATA.verify_zip(path, self.app)
        path = self.package_zip()
        with zipfile.ZipFile(path, "a") as archive:
            for name in ("ClearCapture.app/Contents/._Info.plist", "__MACOSX/ClearCapture.app/Contents/._Info.plist"):
                self.add_member(archive, name, self.appledouble())
        with self.assertRaisesRegex(ValueError, "duplicate AppleDouble"):
            METADATA.verify_zip(path, self.app)

    def test_zip_validates_appledouble_header_and_descriptor_boundaries(self):
        base = self.appledouble(((9, bytes(32)), (2, b"resource")))
        invalid = [b"x" * 26]
        for offset, value in [(0, 0x00051600), (4, 0x00010000), (26, 0), (26, 1), (38, 9),
                              (30, 25), (34, 9999), (42, 51)]:
            changed = bytearray(base)
            struct.pack_into(">I", changed, offset, value)
            invalid.append(bytes(changed))
        for value in (0, 9999):
            changed = bytearray(base)
            struct.pack_into(">H", changed, 24, value)
            invalid.append(bytes(changed))
        for index, content in enumerate(invalid):
            with self.subTest(index=index):
                path = self.package_zip()
                with zipfile.ZipFile(path, "a") as archive:
                    self.add_member(archive, "ClearCapture.app/Contents/._Info.plist", content)
                with self.assertRaises(ValueError):
                    METADATA.verify_zip(path, self.app)

    def test_zip_checks_appledouble_crc_and_size_before_decompression(self):
        name = "ClearCapture.app/Contents/._Info.plist"
        path = self.package_zip()
        with zipfile.ZipFile(path, "a") as archive:
            self.add_member(archive, name, self.appledouble(((9, bytes(32)), (2, b"r" * 8192))))
        self.corrupt_payload(path, name, at_end=True)
        with self.assertRaises(zipfile.BadZipFile):
            METADATA.verify_zip(path, self.app)
        path = self.package_zip()
        with zipfile.ZipFile(path, "a") as archive:
            self.add_member(archive, name, bytes(10 * 1024 * 1024 + 1))
        with patch.object(zipfile.ZipFile, "open", side_effect=AssertionError("oversized metadata opened")):
            with self.assertRaisesRegex(ValueError, "AppleDouble type or size"):
                METADATA.verify_zip(path, self.app)

    def test_zip_compares_real_dot_underscore_files_as_payload(self):
        resource = self.app / "Contents/._real"
        resource.write_bytes(b"actual staged resource")
        path = self.complete_zip()
        METADATA.verify_zip(path, self.app)
        resource.write_bytes(b"x" * resource.stat().st_size)
        with self.assertRaises(ValueError):
            METADATA.verify_zip(path, self.app)

    def test_zip_rejects_conflicting_unicode_path_extra(self):
        name = "ClearCapture.app/Contents/Info.plist"
        unicode_payload = b"\x01" + struct.pack("<I", binascii.crc32(name.encode())) + b"../../outside"
        path = self.app.parent / "unicode-extra.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.write(self.binary, "ClearCapture.app/Contents/MacOS/ClearCapture")
            self.add_member(archive, name, self.info.read_bytes(),
                            extra=struct.pack("<HH", 0x7075, len(unicode_payload)) + unicode_payload)
        with self.assertRaises(ValueError):
            METADATA.verify_zip(path, self.app)

    def test_manifest_preserves_prior_receipts_when_bundle_comparison_fails(self):
        destination = self.app.parent
        path = self.package_zip()
        (destination / "ClearCapture-2.4.6.dmg").write_bytes(b"dmg fixture")
        with patch.object(METADATA, "inspect_native", return_value={"architectures": ["arm64"], "signing": "ad-hoc"}):
            METADATA.create_manifest(self.app, destination, "release")
            manifest = (destination / "package-manifest.json").read_bytes()
            checksums = (destination / "SHA256SUMS.txt").read_bytes()
            with zipfile.ZipFile(path, "a") as archive:
                self.add_member(archive, "ClearCapture.app/Contents/unverified", b"unexpected payload")
            with self.assertRaises(ValueError):
                METADATA.create_manifest(self.app, destination, "release")
        self.assertEqual((destination / "package-manifest.json").read_bytes(), manifest)
        self.assertEqual((destination / "SHA256SUMS.txt").read_bytes(), checksums)

    def test_invalid_plist_root_is_reported_without_traceback(self):
        self.info.write_bytes(plistlib.dumps(["invalid root"]))
        result = subprocess.run(["python3", str(ROOT / "script/package_metadata.py"),
                                 "version", "--plist", str(self.info)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Package validation failed", result.stderr)
        self.assertNotIn("Traceback", result.stderr)

    def test_native_inspection_validates_architecture_and_observed_signing(self):
        self.binary.chmod(0o755)
        with patch.object(METADATA.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, "i386\n", "")):
            with self.assertRaises(ValueError):
                METADATA.inspect_native(self.app)
        samples = [subprocess.CompletedProcess([], 0, "arm64\n", ""),
                   subprocess.CompletedProcess([], 0, "", ""),
                   subprocess.CompletedProcess([], 0, "", "Signature=adhoc\nCodeDirectory v=20500 flags=0x2(adhoc)\n")]
        with patch.object(METADATA.subprocess, "run", side_effect=samples):
            observed = METADATA.inspect_native(self.app)
        self.assertEqual(observed["architectures"], ["arm64"])
        self.assertEqual(observed["signing"], "ad-hoc")
        self.assertFalse(observed["hardenedRuntime"])
        self.assertEqual(observed["notarization"], "not_checked")

    def test_checked_metadata_write_preserves_previous_file_on_publication_error(self):
        path = self.root / "receipt.json"
        path.write_bytes(b"old verified receipt")
        with patch.object(METADATA.os, "replace", side_effect=OSError("write blocked")):
            with self.assertRaises(OSError):
                METADATA.write_checked(path, b"new")
        self.assertEqual(path.read_bytes(), b"old verified receipt")
        self.assertFalse(list(self.root.glob(".clearcapture-metadata-*")))

    def test_build_configuration_is_validated_before_build(self):
        environment = dict(os.environ, CLEARCAPTURE_BUILD_CONFIGURATION="invalid")
        result = subprocess.run(["bash", str(ROOT / "script/build_and_run.sh"), "--build"],
                                env=environment, text=True, capture_output=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn("must be debug or release", result.stderr)

    def test_command_line_tools_only_fails_before_build_or_process_termination(self):
        commands = self.root / "commands"
        commands.mkdir()
        marker = self.root / "unexpected-side-effect"
        stubs = {
            "uname": "printf 'Darwin\\n'",
            "xcrun": "exit 72",
            "swift": f"touch '{marker}'; exit 1",
            "git": f"touch '{marker}'; exit 1",
            "pkill": f"touch '{marker}'; exit 1",
        }
        for name, body in stubs.items():
            stub = commands / name
            stub.write_text("#!/bin/sh\n" + body + "\n")
            stub.chmod(0o755)
        environment = dict(os.environ, PATH=str(commands) + os.pathsep + os.environ["PATH"])
        environment.pop("CLEARCAPTURE_SDK", None)
        result = subprocess.run(["bash", str(ROOT / "script/build_and_run.sh"), "run"],
                                env=environment, text=True, capture_output=True)
        self.assertEqual(result.returncode, 69)
        self.assertIn("Standalone Command Line Tools are insufficient", result.stderr)
        self.assertFalse(marker.exists())

    def test_explicit_compatible_sdk_is_forwarded_to_development_build(self):
        commands = self.root / "commands"
        commands.mkdir()
        sdk = self.root / "Compatible macOS.sdk"
        sdk.mkdir()
        arguments = self.root / "swift-arguments.txt"
        stubs = {
            "uname": "printf 'Darwin\\n'",
            "xcrun": 'test "$1" = --sdk && test "$3" = --show-sdk-path || exit 72\nprintf "%s\\n" "$2"',
            "swift": f'printf "%s\\n" "$@" > "{arguments}"; exit 1',
            "git": "exit 0",
        }
        for name, body in stubs.items():
            stub = commands / name
            stub.write_text("#!/bin/sh\n" + body + "\n")
            stub.chmod(0o755)
        environment = dict(os.environ, PATH=str(commands) + os.pathsep + os.environ["PATH"],
                           CLEARCAPTURE_SDK=str(sdk), CLEARCAPTURE_BUILD_CONFIGURATION="release")
        result = subprocess.run(["bash", str(ROOT / "script/build_and_run.sh"), "--build"],
                                env=environment, text=True, capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(arguments.read_text().splitlines(),
                         ["build", "--sdk", str(sdk), "--configuration", "release", "--product", "ClearCapture"])

    def test_notarized_zip_is_created_after_stapling_the_app(self):
        script = (ROOT / "script/package_macos.sh").read_text()
        payload_submission = script.index('xcrun notarytool submit "$NOTARY_ZIP"')
        app_staple = script.index('xcrun stapler staple "$APP"')
        release_zip = script.index('ditto -c -k --keepParent "$APP" "$ZIP"', app_staple)
        dmg_submission = script.index('xcrun notarytool submit "$DMG"')
        self.assertLess(payload_submission, app_staple)
        self.assertLess(app_staple, release_zip)
        self.assertLess(release_zip, dmg_submission)
        self.assertEqual(script.count("xcrun notarytool submit"), 2)


if __name__ == "__main__":
    unittest.main()
