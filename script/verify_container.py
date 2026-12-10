#!/usr/bin/env python3
"""Run portable acceptance in isolated Linux containers; never launch a Mac app."""
import argparse
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[1]
SWIFT_IMAGE = "swift@sha256:f19aea3f9a889df5884e1186e60be74869613477d99656b598c115a4b91af8a1"
PYTHON_IMAGE = "python@sha256:cb33f7f771ecec2ef1225cf39b159591a040391bd73e4c01f00fdfc4c47611d2"


def timestamp():
    return datetime.now(timezone.utc).isoformat()


def source_hashes():
    files = [ROOT / "Package.swift"]
    for directory in ("Sources", "Tests", "Resources", "script", "tests"):
        files.extend(path for path in (ROOT / directory).rglob("*")
                     if path.is_file() and "__pycache__" not in path.parts)
    files.extend([ROOT / "work/compare-cleanshot-delivery.py", ROOT / "work/test-review/complete_review.py",
                  ROOT / "work/test-review/test_drive_api_contract.py"])
    return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(set(files))}


def write_receipt(output, receipt):
    temporary = output / (".receipt-" + uuid.uuid4().hex + ".tmp")
    try:
        temporary.write_text(json.dumps(receipt, indent=2) + "\n")
        temporary.replace(output / "receipt.json")
    finally:
        temporary.unlink(missing_ok=True)


def run_container(name, image, command, build, output, expected_tests=None):
    container = "clearcapture-check-" + uuid.uuid4().hex
    arguments = ["docker", "run", "--rm", "--name", container, "--network", "none",
                 "--read-only", "--cap-drop", "ALL", "--security-opt", "no-new-privileges",
                 "--pids-limit", "256", "--memory", "2g", "--cpus", "2",
                 "--user", f"{os.getuid()}:{os.getgid()}",
                 "--tmpfs", "/tmp:rw,exec,mode=1777,size=256m",
                 "--env", "XDG_CACHE_HOME=/build/cache",
                 "--env", "SWIFTPM_MODULECACHE_OVERRIDE=/build/module-cache",
                 "--env", "PYTHONDONTWRITEBYTECODE=1",
                 "--volume", f"{ROOT}:/project:ro", "--volume", f"{build}:/build",
                 "--workdir", "/project", image, *command]
    started = timestamp()
    log = output / (name + ".log")
    cleanup = "not-attempted"
    try:
        with log.open("w") as stream:
            try:
                result = subprocess.run(arguments, stdout=stream, stderr=subprocess.STDOUT,
                                        text=True, timeout=600)
                code = result.returncode
            except subprocess.TimeoutExpired:
                stream.write("\nContainer check exceeded its 600 second deadline.\n")
                code = 124
    finally:
        try:
            removed = subprocess.run(["docker", "rm", "--force", container],
                                     capture_output=True, text=True, timeout=30)
            cleanup = "removed" if removed.returncode == 0 else (
                "already-removed" if "No such container" in removed.stderr else "failed")
        except (OSError, subprocess.SubprocessError):
            cleanup = "failed"
    log_bytes = log.read_bytes()
    text = log_bytes.decode("utf-8", errors="replace")
    count = max(map(int, re.findall(r"Executed (\d+) tests?, with 0 failures", text)), default=0)
    python_count = re.search(r"Ran (\d+) tests? in", text)
    if python_count:
        count = int(python_count.group(1))
    count_matches = expected_tests is None or count == expected_tests > 0
    passed = code == 0 and count_matches and cleanup in ("removed", "already-removed")
    return {"name": name, "image": image, "command": command, "startedAt": started,
            "finishedAt": timestamp(), "exitCode": code, "result": "PASS" if passed else "FAIL",
            "expectedTests": expected_tests, "testCountMatches": count_matches,
            "container": container, "cleanup": cleanup,
            "executedTests": count, "log": log.name,
            "logSha256": hashlib.sha256(log_bytes).hexdigest()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=ROOT / "outputs/container-acceptance")
    options = parser.parse_args()
    output = options.output_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)
    receipt = {"verificationType": "isolated Linux containers only", "startedAt": timestamp(),
               "runID": uuid.uuid4().hex, "result": "RUNNING", "checks": [],
               "isolation": {"network": "none", "rootFilesystem": "read-only", "source": "read-only",
                             "capabilities": "none", "newPrivileges": False,
                             "memoryPerContainer": "2g", "cpuLimit": 2, "pidLimit": 256},
               "notVerified": ["AppKit/SwiftUI native type-check and UI runtime", "native UI control acceptance (docs/ui-control-acceptance.csv)",
                               "Screen Recording permissions", "clipboard/drag recipients",
                               "Google Drive synchronization", "Developer ID/notarization/Gatekeeper"]}
    run_output = output / "runs" / receipt["runID"]
    receipt["logDirectory"] = str(run_output.relative_to(output))
    write_receipt(output, receipt)
    before = None
    try:
        if ":" in str(ROOT):
            raise ValueError("Docker bind source path must not contain a colon")
        before = source_hashes()
        receipt["sourceHashes"] = before
        run_output.mkdir(parents=True)
        swift_tests = sum(len(re.findall(r"\bfunc\s+test\w+\s*\(", path.read_text()))
                          for path in (ROOT / "Tests/CaptureCoreTests").glob("*.swift"))
        python_tests = sum(isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef))
                           and node.name.startswith("test")
                           for path in (ROOT / "tests").glob("test_*.py")
                           for node in ast.walk(ast.parse(path.read_text())))
        schema_tests = sum(isinstance(node, ast.FunctionDef) and node.name.startswith("test")
                           for node in ast.walk(ast.parse(
                               (ROOT / "work/test-review/test_drive_api_contract.py").read_text())))
        for image in (SWIFT_IMAGE, PYTHON_IMAGE):
            if subprocess.run(["docker", "image", "inspect", image],
                              capture_output=True, timeout=30).returncode:
                subprocess.run(["docker", "pull", image], check=True, timeout=600)
        checks = receipt["checks"]
        with tempfile.TemporaryDirectory(prefix="clearcapture-container-") as temporary:
            build = Path(temporary)
            checks.append(run_container("swift-environment", SWIFT_IMAGE,
                          ["bash", "-c", "set -eu; uname -s; swift --version"], build, run_output))
            for configuration in ("debug", "release"):
                checks.append(run_container("swift-" + configuration, SWIFT_IMAGE,
                              ["swift", "test", "--configuration", configuration,
                               "--scratch-path", "/build/" + configuration,
                               "--cache-path", "/build/cache", "--config-path", "/build/config",
                               "--security-path", "/build/security"], build, run_output, swift_tests))
            checks.append(run_container("native-source-parser", SWIFT_IMAGE,
                          ["bash", "-c", "set -eu; swiftc -frontend -parse Sources/ClearCapture/*/*.swift Tests/ClearCaptureMacTests/*.swift"],
                          build, run_output))
            checks.append(run_container("python-regressions", PYTHON_IMAGE,
                          ["python3", "-B", "-m", "unittest", "discover", "-s", "tests", "-v"],
                          build, run_output, python_tests))
            checks.append(run_container("drive-schema-contracts", PYTHON_IMAGE,
                          ["python3", "-B", "work/test-review/test_drive_api_contract.py",
                           "--schema", "tests/fixtures/review/work/test-review/drive-v3-discovery.json",
                           "--output", "/build/drive-schema-receipt.json"],
                          build, run_output, schema_tests))
            schema_receipt = build / "drive-schema-receipt.json"
            if schema_receipt.exists():
                (run_output / schema_receipt.name).write_bytes(schema_receipt.read_bytes())
        after = source_hashes()
        receipt["sourcesUnchanged"] = before == after
        receipt["changedSources"] = sorted(path for path in before.keys() | after.keys()
                                           if before.get(path) != after.get(path))
        passed = receipt["sourcesUnchanged"] and all(check["result"] == "PASS" for check in checks)
        receipt["result"] = "PASS" if passed else "FAIL"
    except (OSError, ValueError, SyntaxError, subprocess.SubprocessError) as error:
        receipt["result"] = "FAIL"
        receipt["error"] = str(error)
    finally:
        receipt["finishedAt"] = timestamp()
        if run_output.is_dir():
            write_receipt(run_output, receipt)
        write_receipt(output, receipt)
    print(json.dumps({"result": receipt["result"], "checks": [
        {key: check[key] for key in ("name", "result", "executedTests")} for check in receipt["checks"]],
        "sourcesUnchanged": receipt.get("sourcesUnchanged"), "error": receipt.get("error"),
        "receipt": str(output / "receipt.json")}, indent=2))
    return 0 if receipt["result"] == "PASS" else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Container verification failed: {error}")
        raise SystemExit(1)
