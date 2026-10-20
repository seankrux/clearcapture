"""Run bounded implementation checks and write source-bound, read-back receipts."""
import datetime
import hashlib
import json
from pathlib import Path
import platform
import plistlib
import re
import subprocess
import sys
import tomllib

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def sources():
    paths = [ROOT / name for name in ['Package.swift', 'README.md', 'Resources/Info.plist', '.codex/environments/environment.toml']]
    for directory in ['Sources', 'Tests', 'tests', 'script', 'docs']:
        paths += [p for p in (ROOT / directory).rglob('*') if p.is_file() and '__pycache__' not in p.parts]
    paths += [ROOT / 'work/compare-cleanshot-delivery.py', ROOT / 'work/test-review/complete_review.py',
              ROOT / 'work/test-review/reviewed-design.json', ROOT / 'work/test-review/test_drive_api_contract.py']
    return {str(p.relative_to(ROOT)): digest(p) for p in sorted(set(paths))}


def main():
    work = ROOT / 'work/implementation-fix'
    work.mkdir(parents=True, exist_ok=True)
    before = sources()
    commands = [
        ('swift-tests', ['bash', 'script/test_portable.sh']),
        ('python-regressions', [sys.executable, '-B', '-m', 'unittest', 'discover', '-s', 'tests', '-v']),
        ('shell-syntax', ['bash', '-n', 'script/build_and_run.sh', 'script/package_macos.sh', 'script/test_portable.sh']),
    ]
    results = []
    logs = {}
    for name, command in commands:
        process = subprocess.run(command, cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        path = work / (name + '.log')
        path.write_text(process.stdout)
        logs[name] = process.stdout
        results.append({'name': name, 'command': command, 'exit_code': process.returncode,
                        'log': str(path.relative_to(ROOT)), 'log_sha256': digest(path)})
        print(name + ': ' + ('passed' if process.returncode == 0 else 'FAILED'), flush=True)
        if process.returncode:
            print(process.stdout[-6000:], flush=True)

    info = plistlib.loads((ROOT / 'Resources/Info.plist').read_bytes())
    environment = tomllib.loads((ROOT / '.codex/environments/environment.toml').read_text())
    metadata = (info['CFBundleIdentifier'] == 'com.seankrux.ClearCapture'
                and info['CFBundleExecutable'] == 'ClearCapture' and info['LSMinimumSystemVersion'] == '14.0'
                and any(a.get('name') == 'Run' and a.get('command') == './script/build_and_run.sh'
                        for a in environment['actions']))
    after = sources()
    native = platform.system() == 'Darwin'
    swift_counts = re.findall(r'Executed (\d+) tests?, with 0 failures', logs['swift-tests'])
    core_counts = re.findall(r"Test Suite 'CaptureCoreTests' passed[^\n]*\n\s*Executed (\d+) tests?, with 0 failures", logs['swift-tests'])
    python_counts = re.findall(r'Ran (\d+) tests?', logs['python-regressions'])
    passed = all(item['exit_code'] == 0 for item in results) and metadata and before == after
    result = {
        'checked_at_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'status': 'bounded_checks_passed_native_runtime_unverified' if passed else 'failed',
        'implementation': 'Independent ClearCapture source; no vendor code or binary used by build',
        'commands': results,
        'swift_core_tests_passed': int(core_counts[-1]) if core_counts and results[0]['exit_code'] == 0 else 0,
        'swift_total_test_cases_passed': max(map(int, swift_counts), default=0) if results[0]['exit_code'] == 0 else 0,
        'python_regression_tests_passed': int(python_counts[-1]) if python_counts and results[1]['exit_code'] == 0 else 0,
        'native_source_syntax_parsed': results[0]['exit_code'] == 0,
        'native_app_typechecked_or_built': native and results[0]['exit_code'] == 0,
        'native_image_tests_run': native and results[0]['exit_code'] == 0,
        'capture_or_ui_runtime_verified': False,
        'drive_folder_delivery_runtime_verified': False,
        'direct_drive_api_implemented': False,
        'authenticated_drive_requests': 0,
        'apple_distribution_trust_verified': False,
        'bundle_and_run_metadata_valid': metadata,
        'review_fixes': [{'id': value, 'status': 'fixed_regression_verified' if passed else 'not_verified_current_run'} for value in ['F01', 'F02', 'F03']],
        'source_hashes': before,
        'sources_unchanged_during_checks': before == after,
        'native_blocker': 'Linux host has no macOS SDK/AppKit/SwiftUI runtime. The build script exits 69. XcodeBuildMCP exposes discovery/simulator support but no enabled macOS build/test tools. Its discovery does not identify this SwiftPM package as an Xcode project.',
        'next_native_step': 'Run swift test and script/build_and_run.sh on a Mac with macOS 14+, then execute docs/MAC_ACCEPTANCE.md with user-granted capture and Drive folder access.',
    }
    out = ROOT / 'outputs/clearcapture-implementation-verification.json'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(result, indent=2) + '\n')
    if json.loads(out.read_text()) != result:
        raise RuntimeError('Implementation receipt read-back failed')
    if not passed:
        raise SystemExit(1)
    print(json.dumps({key: result[key] for key in ['status', 'swift_core_tests_passed',
          'python_regression_tests_passed', 'native_source_syntax_parsed', 'native_app_typechecked_or_built',
          'sources_unchanged_during_checks']}, indent=2))


if __name__ == '__main__':
    main()
