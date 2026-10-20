from __future__ import annotations

import datetime
import hashlib
import json
import os
from pathlib import Path
import plistlib
import stat
import struct
import zipfile


def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def verify_artifacts(workspace=None, source_app=None):
    workspace = Path(workspace) if workspace is not None else Path(__file__).resolve().parents[1]
    source = Path(source_app) if source_app is not None else Path('/home/contabo/work/cleanshot-re-20261020/extracted/CleanShot X.app')
    outputs = workspace / 'outputs'
    archive = outputs / 'CleanShot-X-5.0.1-app-bundle.zip'
    vendor_dmg = workspace / 'work/CleanShot-X-5.0.1.dmg'
    delivered_dmg = outputs / 'CleanShot-X-5.0.1.dmg'
    inventory = json.loads((workspace / 'work/resource-inventory.json').read_text())
    primary = {e['path']: e for e in inventory['entries'] if ':com.apple.' not in e['path']}
    sidecars = [e['path'] for e in inventory['entries'] if ':com.apple.' in e['path']]
    errors = []
    files = links = directories = 0
    seen = set()
    plist_data = main_data = None
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None:
            errors.append('ZIP CRC error')
        for item in z.infolist():
            root, _, rel = item.filename.rstrip('/').partition('/')
            if root != 'CleanShot X.app':
                errors.append(f'Unexpected archive root: {item.filename}')
                continue
            local = source / rel
            original_mode = local.lstat().st_mode
            archived_mode = item.external_attr >> 16
            if original_mode != archived_mode:
                errors.append(f'Mode differs: {rel}')
            if item.is_dir():
                directories += 1
                continue
            if rel in seen:
                errors.append(f'Duplicate archive entry: {rel}')
            seen.add(rel)
            retained = primary.get(rel)
            if retained is None:
                errors.append(f'Unexpected archive leaf: {rel}')
                continue
            data = z.read(item)
            if stat.S_ISLNK(archived_mode):
                links += 1
                target = data.decode('utf-8')
                if retained['kind'] != 'symlink' or target != os.readlink(local) or target != retained['target']:
                    errors.append(f'Symlink differs: {rel}')
            else:
                files += 1
                hashed = hashlib.sha256(data).hexdigest()
                if retained['kind'] != 'file' or hashed != digest(local) or hashed != retained['sha256'] or len(data) != retained['size']:
                    errors.append(f'File differs: {rel}')
            if rel == 'Contents/Info.plist':
                plist_data = plistlib.loads(data)
            if rel == 'Contents/MacOS/CleanShot X':
                main_data = data
        expected_leaves = {p for p, e in primary.items() if e['kind'] in ('file', 'symlink')}
        for missing in sorted(expected_leaves - seen):
            errors.append(f'Missing primary archive leaf: {missing}')

    if plist_data is None or main_data is None:
        raise ValueError('Archive is missing app metadata or executable')
    magic, count = struct.unpack_from('>II', main_data, 0)
    if magic != 0xCAFEBABE:
        raise ValueError('Expected universal Mach-O executable')
    cpu_names = {0x1000007: 'x86_64', 0x100000C: 'arm64'}
    architectures = [cpu_names.get(struct.unpack_from('>I', main_data, 8 + i * 20)[0], 'unknown') for i in range(count)]
    dmg_hash = digest(delivered_dmg)
    download_hash = digest(vendor_dmg)
    official_hash = '85ab95c8a4be4fb650a94ec087a7e7d89f4e6bda9c18611cdd44ab6a3edb1cf1'
    if not dmg_hash == download_hash == official_hash:
        errors.append('Delivered DMG does not match original vendor download and retained acquisition hash')

    receipt = {
        'status': 'passed' if not errors else 'failed',
        'checked_at_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'comparison': 'Original vendor CleanShot X 5.0.1 versus delivered ZIP of the same application',
        'source_app': str(source),
        'zip': {'file': archive.name, 'bytes': archive.stat().st_size, 'sha256': digest(archive)},
        'dmg': {'file': delivered_dmg.name, 'bytes': delivered_dmg.stat().st_size, 'sha256': dmg_hash, 'matches_retained_vendor_download_and_acquisition_hash': dmg_hash == download_hash == official_hash},
        'bundle': {'id': plist_data['CFBundleIdentifier'], 'version': plist_data['CFBundleShortVersionString'], 'build': plist_data.get('CFBundleVersion'), 'minimum_macos': plist_data.get('LSMinimumSystemVersion'), 'architectures': architectures, 'main_executable_sha256': hashlib.sha256(main_data).hexdigest()},
        'matching_primary_files': files,
        'matching_symlinks': links,
        'matching_directory_modes': directories,
        'all_primary_bytes_match_source_and_retained_inventory': not errors,
        'all_archive_unix_modes_match_source': not errors,
        'omitted_extraction_xattr_sidecars': len(sidecars),
        'replacement_app_implemented': False,
        'application_runtime_launched': False,
        'visual_or_performance_comparison_performed': False,
        'apple_trust_or_notarization_validated': False,
        'errors': errors,
    }
    if errors:
        raise ValueError('Current artifact verification failed: ' + '; '.join(errors))
    return receipt


def main():
    workspace = Path(__file__).resolve().parents[1]
    receipt = verify_artifacts(workspace)
    receipt_path = workspace / 'outputs/cleanshot-side-by-side-verification.json'
    receipt_path.write_text(json.dumps(receipt, indent=2) + '\n')
    if json.loads(receipt_path.read_text()) != receipt:
        raise RuntimeError('Artifact receipt failed read-back')
    print(json.dumps(receipt, indent=2))


if __name__ == '__main__':
    main()
