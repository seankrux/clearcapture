"""Regression checks for evidence publishing, including optimized Python."""
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / 'tests/fixtures/review'


class ReviewValidationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.work = self.root / 'work/test-review'
        self.out = self.root / 'outputs'
        self.work.mkdir(parents=True)
        self.out.mkdir()
        files = [
            'outputs/cleanshot-improvement-spec.md', 'outputs/cleanshot-drive-build-backlog.md',
            'outputs/cleanshot-reconstruction-blueprint.md',
            'work/test-review/before-cleanshot-improvement-spec.md',
            'work/test-review/runtime-discovery.json', 'work/test-review/reviewed-design.json',
            'work/test-review/drive-api-contract-tests.json', 'work/test-review/drive-v3-discovery.json',
            'work/compare-cleanshot-delivery.py', 'work/resource-inventory.json',
        ]
        for rel in files:
            dest = self.root / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            source = ROOT / rel if rel.endswith('.py') else FIXTURES / rel
            shutil.copyfile(source, dest)
        # A historical success must never replace fresh archive verification.
        (self.out / 'cleanshot-side-by-side-verification.json').write_text(
            json.dumps({'status': 'passed', 'matching_primary_files': 181}))
        (self.out / 'cleanshot-test-review.md').write_text('previous report')

    def target(self, optimization=0):
        path = ROOT / 'work/test-review/complete_review.py'
        ns = {'__name__': 'regression_target', '__file__': str(self.work / 'complete_review.py')}
        exec(compile(path.read_text(), str(path), 'exec', optimize=optimization), ns)
        return ns

    def test_missing_current_archives_fail_despite_passing_receipt(self):
        with self.assertRaises(FileNotFoundError):
            self.target()['main']()
        self.assertEqual((self.out / 'cleanshot-test-review.md').read_text(), 'previous report')

    def test_corrupt_current_archive_fails_despite_passing_receipt(self):
        from zipfile import BadZipFile
        (self.out / 'CleanShot-X-5.0.1-app-bundle.zip').write_bytes(b'corrupt')
        with self.assertRaises(BadZipFile):
            self.target()['main']()
        self.assertEqual((self.out / 'cleanshot-test-review.md').read_text(), 'previous report')

    def test_removed_contract_body_requires_new_manual_review(self):
        path = self.out / 'cleanshot-improvement-spec.md'
        import re
        path.write_text(re.sub(r'\*\*Account isolation\.\*\*[^\n]*',
                              '**Account isolation.**', path.read_text()))
        target = self.target()
        with self.assertRaisesRegex(target['ReviewValidationError'], 'new manual review required'):
            target['main']()
        self.assertEqual((self.out / 'cleanshot-test-review.md').read_text(), 'previous report')

    def test_failed_api_is_rejected_with_and_without_optimization(self):
        path = self.work / 'drive-api-contract-tests.json'
        api = json.loads(path.read_text())
        api['status'] = 'failed'
        api['cases'][0]['status'] = 'failed'
        path.write_text(json.dumps(api))
        for optimization in (0, 1, 2):
            with self.subTest(optimization=optimization):
                target = self.target(optimization)
                with self.assertRaisesRegex(target['ReviewValidationError'], 'API test receipt did not pass'):
                    target['main']()
        self.assertEqual((self.out / 'cleanshot-test-review.md').read_text(), 'previous report')

    def test_schema_change_invalidates_saved_api_receipt(self):
        (self.work / 'drive-v3-discovery.json').write_text('{}')
        target = self.target(1)
        with self.assertRaisesRegex(target['ReviewValidationError'], 'current schema'):
            target['main']()

    def test_duplicate_api_cases_are_rejected(self):
        path = self.work / 'drive-api-contract-tests.json'
        api = json.loads(path.read_text())
        api['cases'][1] = api['cases'][0]
        path.write_text(json.dumps(api))
        target = self.target(1)
        with self.assertRaisesRegex(target['ReviewValidationError'], 'incomplete or failed'):
            target['main']()

    def test_unmodified_reviewed_contracts_are_accepted(self):
        result = self.target()['load_reviewed_documents']()
        self.assertEqual(len(result['findings']), 7)

    def test_duplicate_review_document_cannot_leave_a_document_unbound(self):
        path = self.work / 'reviewed-design.json'
        manifest = json.loads(path.read_text())
        manifest['documents'][1] = manifest['documents'][0]
        path.write_text(json.dumps(manifest))
        target = self.target(1)
        with self.assertRaisesRegex(target['ReviewValidationError'], 'document set is incomplete'):
            target['load_reviewed_documents']()

    def test_artifact_verifier_import_has_no_publishing_side_effect(self):
        path = ROOT / 'work/compare-cleanshot-delivery.py'
        receipt = ROOT / 'outputs/cleanshot-side-by-side-verification.json'
        existed = receipt.exists()
        before = hashlib.sha256(receipt.read_bytes()).hexdigest() if existed else None
        self.assertTrue(callable(runpy.run_path(str(path))['verify_artifacts']))
        self.assertEqual(existed, receipt.exists())
        if existed:
            self.assertEqual(before, hashlib.sha256(receipt.read_bytes()).hexdigest())


if __name__ == '__main__':
    unittest.main()
