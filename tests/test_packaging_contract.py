import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest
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


if __name__ == "__main__":
    unittest.main()
