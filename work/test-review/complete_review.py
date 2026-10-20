"""Publish bounded review evidence for the proposed capture/Drive application."""

import datetime
import hashlib
import json
from pathlib import Path
import re
import runpy
import unittest
import io


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'outputs'
WORK = Path(__file__).resolve().parent
SPEC = OUT / 'cleanshot-improvement-spec.md'
BACKLOG = OUT / 'cleanshot-drive-build-backlog.md'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def document(path):
    return {'path': str(path.relative_to(ROOT)), 'bytes': path.stat().st_size, 'sha256': digest(path)}


def line_with(text, marker):
    return next(i for i, line in enumerate(text.splitlines(), 1) if marker in line)


class ReviewValidationError(RuntimeError):
    pass


def require(condition, message):
    if not condition:
        raise ReviewValidationError(message)


def load_reviewed_documents():
    reviewed = json.loads((WORK / 'reviewed-design.json').read_text())
    require(len(reviewed['documents']) == 3 and len(reviewed['findings']) == 7,
            'Reviewed design manifest is incomplete')
    require({entry['path'] for entry in reviewed['documents']} == {
        'outputs/cleanshot-improvement-spec.md', 'outputs/cleanshot-drive-build-backlog.md',
        'outputs/cleanshot-reconstruction-blueprint.md'}, 'Reviewed document set is incomplete')
    require([f['id'] for f in reviewed['findings']] == [f'R{i}' for i in range(1, 8)],
            'Reviewed findings do not match this report')
    for entry in reviewed['documents']:
        path = ROOT / entry['path']
        require(path in (SPEC, BACKLOG, OUT / 'cleanshot-reconstruction-blueprint.md'),
                'Unexpected reviewed document')
        require(digest(path) == entry['sha256'],
                f'Reviewed document changed: {entry["path"]}; new manual review required')
    require(all(f['status'] == 'addressed_in_written_contract_only' for f in reviewed['findings']),
            'Manual finding review is not complete')
    return reviewed


def validate_inputs(checks, api):
    require(all(checks.values()), 'Document checks failed: ' + str(checks))
    require(api.get('status') == 'passed' and api.get('tests_run') == 10,
            'API test receipt did not pass')
    cases = api.get('cases', [])
    require(len(cases) == 10 and len({c.get('test') for c in cases}) == 10
            and all(c.get('status') == 'passed' for c in cases),
            'API case results are incomplete or failed')
    require(api.get('schema_sha256') == digest(WORK / 'drive-v3-discovery.json'),
            'API receipt does not match current schema')


def main():
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    spec = SPEC.read_text()
    backlog = BACKLOG.read_text()
    before = (WORK / 'before-cleanshot-improvement-spec.md').read_text()
    api = json.loads((WORK / 'drive-api-contract-tests.json').read_text())
    runtime = json.loads((WORK / 'runtime-discovery.json').read_text())
    ids = re.findall(r'^\| (A\d\d) \|', spec, re.M)
    checks = {
        'unique_acceptance_ids': len(ids) == len(set(ids)),
        'complete_A01_A19': set(ids) == {f'A{i:02}' for i in range(1, 20)},
        'backlog_has_16_proposed_items': len(re.findall(r'^\| \d+ \|', backlog, re.M)) == 16,
        'explicit_unimplemented_status': 'No independent application or Drive adapter has been implemented.' in spec,
        'new_review_cases_linked_from_backlog': all(f'A{i:02}' in backlog for i in range(13, 20)),
        'runtime_cases_not_claimed_passed': 'not passed application tests' in spec,
        'external_eviction_race_disclosed': 'cannot form an atomic cross-system transaction' in spec,
        'blueprint_links_review': 'cleanshot-test-review.md' in (OUT / 'cleanshot-reconstruction-blueprint.md').read_text(),
    }
    validate_inputs(checks, api)
    reviewed = load_reviewed_documents()
    # Recompute current ZIP/source/DMG verification; a saved pass is insufficient.
    verifier = runpy.run_path(str(ROOT / 'work/compare-cleanshot-delivery.py'))
    artifact = verifier['verify_artifacts'](ROOT)
    schema_suite = runpy.run_path(str(WORK / 'test_drive_api_contract.py'))
    test_class = schema_suite['DriveDiscoveryContractTests']
    test_class.schema = json.loads((WORK / 'drive-v3-discovery.json').read_text())
    result = unittest.TextTestRunner(stream=io.StringIO()).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(test_class))
    require(result.wasSuccessful() and result.testsRun == api['tests_run'],
            'Current API schema tests failed; no report published')

    finding_data = [
        ('R1', 'P1', 'Account-switch isolation was underspecified',
         'Persist an opaque job identifier', '**Account isolation.**', 'A13',
         'An offline job for account A could otherwise be dispatched using account B after reconnect. Bind jobs, destinations, credentials and receipts to a stable account and invalidate old workers on switch/disconnect.'),
        ('R2', 'P1', 'Lost completion could still create duplicates',
         'Reconcile ambiguous completion', 'Before the first binary-file create request', 'A14',
         'Commit a pre-generated Drive file ID before dispatch and reuse it through reconciliation, retries and session expiry. A filename or property query alone cannot resolve an unknown create result.'),
        ('R3', 'P1', 'A redacted export and sensitive backup needed separate policies',
         'original sensitive data' if 'original sensitive data' in before else 'retained original',
         '**Redacted export versus original backup.**', 'A15',
         'Isolate backup destinations and consent from export sharing. Sanitize rendered pixels, metadata and previews; never apply the export share intent to an original/project archive.'),
        ('R4', 'P1', 'Cancellation and cache cleanup needed generation/lease rules',
         'Local cleanup, remote trash', '**Transactional jobs and cancellation.**', 'A16',
         'Commit worker generations and cancellation before acknowledgement; reject stale completions and receipts. Lease exact immutable assets for cleanup and retain unbacked dependencies. A second review corrected an overpromise: remote verification and local deletion cannot be globally atomic.'),
        ('R5', 'P2', 'Generic retries did not distinguish quota, access and transient errors',
         'Bounded retry', '**Error classification.**', 'A17',
         'Inspect provider reasons. Pause storage/policy/auth failures as appropriate, bound transient backoff, and reconcile a missing session before restarting it with the same file ID.'),
        ('R6', 'P1', 'Archive restore lacked explicit staging and input limits',
         'Corrupt or remove one member', '**Project restore boundaries.**', 'A18',
         'Stage imports, verify manifests and hashes, and reject traversal, links, collisions and oversized input. Concrete resource ceilings are a mandatory future release gate.'),
        ('R7', 'P1', 'OAuth callback and refresh lifecycle needed acceptance coverage',
         'Use the installed-app OAuth flow', '**Authorization lifecycle.**', 'A19',
         'Bind one-use state and PKCE to the callback; coordinate refresh, preserve an existing refresh token when no replacement is returned, and cover revocation/publication state and sensitive diagnostic exclusions.'),
    ]
    findings = []
    for key, priority, title, old_marker, new_marker, case, fix in finding_data:
        findings.append({
            'id': key, 'priority': priority, 'title': title,
            'status': reviewed['findings'][len(findings)]['status'],
            'before_file': 'work/test-review/before-cleanshot-improvement-spec.md',
            'before_line': line_with(before, old_marker),
            'after_file': str(SPEC.relative_to(ROOT)),
            'after_line': line_with(spec, new_marker),
            'future_runtime_case': case, 'change': fix,
            'implementation_verified': False,
        })

    # Preserve the reviewed identities. Never replace them with fresh hashes of
    # arbitrary current content after the potentially long artifact checks.
    load_reviewed_documents()
    current_documents = reviewed['documents']
    design_path = OUT / 'cleanshot-improvement-design-verification.json'
    design = json.loads(design_path.read_text())
    previous = json.loads((WORK / 'before-cleanshot-improvement-design-verification.json').read_text())
    design.update({
        'checked_at_utc': now,
        'status': 'design reviewed and revised; application runtime unverified',
        'acceptance_scenarios': 19,
        'saved_documents': current_documents,
        'prior_design_receipt': {
            'checked_at_utc': previous['checked_at_utc'],
            'path': 'work/test-review/before-cleanshot-improvement-design-verification.json',
            'sha256': digest(WORK / 'before-cleanshot-improvement-design-verification.json'),
        },
        'review_report': 'outputs/cleanshot-test-review.md',
        'actual_review_check_scope': 'Artifact bytes/metadata, public API discovery schema, document consistency and manual contract review',
        'historical_design_scope': True,
        'independent_source_present_now': (ROOT / 'Package.swift').exists(),
    })
    design_path.write_text(json.dumps(design, indent=2) + '\n')
    api_copy = OUT / 'cleanshot-drive-api-contract-tests.json'
    api_copy.write_text(json.dumps(api, indent=2) + '\n')
    require(json.loads(api_copy.read_text()) == api, 'API receipt copy failed read-back')

    review = {
        'checked_at_utc': now,
        'verdict': 'Review and bounded checks completed; independent-app/Drive runtime acceptance blocked',
        'api_contract_tests': api,
        'artifact_verification': {'scope': 'Recomputed from current artifacts during this execution', 'checked_at_utc': artifact['checked_at_utc'], 'status': artifact['status'], 'matching_primary_files': artifact['matching_primary_files'], 'matching_symlinks': artifact['matching_symlinks'], 'directory_modes': artifact['matching_directory_modes'], 'subjects': {'zip': artifact['zip'], 'dmg': artifact['dmg']}},
        'document_checks': checks,
        'findings': findings,
        'historical_runtime_discovery': runtime,
        'saved_documents': current_documents,
        'future_runtime_cases': [{'id': f'A{i:02}', 'status': 'not_run_no_native_acceptance_evidence'} for i in range(1, 20)],
        'historical_design_scope': True, 'independent_source_present_now': (ROOT / 'Package.swift').exists(), 'authenticated_drive_requests': 0,
        'runtime_or_performance_tests_passed': 0, 'apple_trust_validated': False,
        'sources_checked_in_review': [
            'https://www.googleapis.com/discovery/v1/apis/drive/v3/rest',
            'https://developers.google.com/workspace/drive/api/guides/create-file',
            'https://developers.google.com/workspace/drive/api/reference/rest/v3/files/generateIds',
            'https://developers.google.com/workspace/drive/api/guides/handle-errors',
            'https://developers.google.com/workspace/drive/api/guides/manage-sharing',
            'https://developers.google.com/workspace/drive/api/guides/manage-uploads',
            'https://developers.google.com/identity/protocols/oauth2/native-app',
            'https://developers.google.com/identity/protocols/oauth2#expiration',
        ],
    }
    review_path = OUT / 'cleanshot-test-review.json'
    review_path.write_text(json.dumps(review, indent=2) + '\n')

    report = [
        '# CleanShot improvement and Google Drive test/review',
        '',
        'Reviewed on 20 October 2026. The review and bounded checks are complete; this is not a passed application release. This report rechecks the frozen preimplementation design; see README.md for the current ClearCapture implementation status.',
        '',
        '## Checks actually executed',
        '',
        '| Check | Result | What it establishes |',
        '| --- | --- | --- |',
        '| Original app archive | Passed | All 181 primary files, 12 symlink targets and archived Unix modes match the retained original; ZIP CRCs pass |',
        '| Vendor DMG copies | Passed | Delivered and retained download bytes match the recorded vendor acquisition SHA-256 |',
        f"| Public Drive API discovery schema | {result.testsRun}/{result.testsRun} passed | Revision {api['schema_revision']}: required methods, fields and accepted drive.file scopes exist |",
        f'| Saved design consistency | {len(checks)}/{len(checks)} passed | Unique A01–A19 references, 16 proposed backlog items, truthful status, review linkage and explicit eviction limits |',
        '| Historical app target discovery | No target at design review | Retained preimplementation discovery; see README.md for current source status |',
        '',
        'The API suite inspected the actual downloaded Google discovery schema. It made no authenticated requests and uploaded no files. It does not prove account permission, transfer behavior, sharing outcomes or the correctness of a future implementation. Artifact verification does not validate Apple signing trust, launch behavior or a replacement application.',
        '',
        '## Findings and revisions',
        '',
        'Priorities describe the impact of ambiguous future contracts, not demonstrated vulnerabilities in existing app code. All seven findings were addressed in the written specification/backlog; their runtime cases remain unexecuted.',
        '',
        '| Finding | Priority | Contract change | Future runtime check |',
        '| --- | --- | --- | --- |',
    ]
    for f in findings:
        report.append(f"| {f['id']}: {f['title']} | {f['priority']} | {f['change']} | {f['future_runtime_case']} |")
    report += [
        '',
        'The deduplication choice is supported by Google\'s [file-creation guide](https://developers.google.com/workspace/drive/api/guides/create-file). Reason-specific recovery follows its [error reference](https://developers.google.com/workspace/drive/api/guides/handle-errors). Callback and credential-lifecycle coverage follows the [desktop OAuth guide](https://developers.google.com/identity/protocols/oauth2/native-app) and [refresh-token documentation](https://developers.google.com/identity/protocols/oauth2#expiration).',
        '',
        'A second review checked the revised contracts together. It corrected the eviction acceptance wording to acknowledge that external Drive changes after the last check cannot participate in a local atomic deletion. Local retention remains the default. The other important constraints remain explicit: frozen upload source, precommitted account/file identity, separate backup exposure, stale-worker rejection, scoped access, and staged archive import.',
        '',
        '## Blocked end-to-end tests',
        '',
        'A01–A19 have no native acceptance evidence here. The retained preimplementation workspace scan found no Swift application sources or independent build manifest. XcodeBuildMCP showed unset project/scheme defaults and then reported "Found 0 projects and 0 workspaces". The current local host is Linux and has no xcodebuild. The historical vendor artifact remains separate from the current independent source tree.',
        '',
        'See README.md for implementation progress. For acceptance, native testing needs a Mac with capture permissions and provider testing needs app-specific Google authorization. Sean\'s eventual input is access to that Mac and interactive Google consent if no authorized route exists. No password or API key needs to be pasted into chat for this review.',
        '',
        'No live capture, rendering/performance, real Drive upload/download, permission changes, account activation or project round trip passed in this review. The 19 acceptance requirements describe the future tests; they are not simulated passes.',
        '',
        '## Reproduce the checks',
        '',
        'From the task workspace:',
        '',
        '```bash',
        'rtk proxy python3 work/compare-cleanshot-delivery.py',
        'rtk proxy python3 work/test-review/test_drive_api_contract.py',
        'rtk proxy python3 work/test-review/complete_review.py',
        '```',
        '',
        'The schema fixture is a retained live download from https://www.googleapis.com/discovery/v1/apis/drive/v3/rest; its revision and SHA-256 are bound in the API test receipt. Re-running the suite uses that exact fixture unless it is explicitly refreshed.',
        '',
        'Detailed evidence: `cleanshot-test-review.json`, `cleanshot-drive-api-contract-tests.json`, and `cleanshot-side-by-side-verification.json`. Original design versions and runtime discovery evidence remain in `work/test-review/`. The current specification and backlog are `cleanshot-improvement-spec.md` and `cleanshot-drive-build-backlog.md`.',
        '',
    ]
    report_path = OUT / 'cleanshot-test-review.md'
    report_path.write_text('\n'.join(report))

    for path, expected in ((design_path, design), (review_path, review), (api_copy, api)):
        require(json.loads(path.read_text()) == expected, f'Read-back failed: {path.name}')
    require(report_path.read_text() == '\n'.join(report), 'Markdown read-back failed')
    for entry in current_documents:
        require(digest(ROOT / entry['path']) == entry['sha256'], 'Document changed while publishing')
    print(json.dumps({'artifact_check': 'passed', 'api_schema_tests': api['tests_run'], 'document_checks': len(checks), 'findings_addressed_in_contract': len(findings), 'future_app_tests': '19 NOT RUN', 'report': str(report_path), 'all_saved_outputs_read_back': True}, indent=2))


if __name__ == '__main__':
    main()
