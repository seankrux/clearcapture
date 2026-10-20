"""Check proposed integration prerequisites against Google's real discovery schema.

These checks inspect a downloaded public API contract. They do not authenticate,
upload files, execute a clone, or prove an account grants any permission.
"""

import argparse
import datetime
import hashlib
import json
from pathlib import Path
import sys
import unittest


DRIVE_FILE = 'https://www.googleapis.com/auth/drive.file'


class DriveDiscoveryContractTests(unittest.TestCase):
    schema = None

    def method(self, resource, name):
        return self.schema['resources'][resource]['methods'][name]

    def properties(self, name):
        return self.schema['schemas'][name]['properties']

    def test_01_public_document_is_drive_v3(self):
        self.assertEqual(self.schema['name'], 'drive')
        self.assertEqual(self.schema['version'], 'v3')
        self.assertEqual(self.schema['rootUrl'], 'https://www.googleapis.com/')

    def test_02_create_supports_scoped_resumable_binary_upload(self):
        create = self.method('files', 'create')
        self.assertIn(DRIVE_FILE, create['scopes'])
        self.assertEqual(create['httpMethod'], 'POST')
        self.assertTrue(create['mediaUpload']['protocols']['resumable']['path'])
        self.assertEqual(create['request']['$ref'], 'File')

    def test_03_scoped_id_generation_and_explicit_file_id_exist(self):
        method = self.method('files', 'generateIds')
        self.assertIn(DRIVE_FILE, method['scopes'])
        self.assertEqual(method['httpMethod'], 'GET')
        self.assertEqual(method['path'], 'files/generateIds')
        self.assertEqual(method['response']['$ref'], 'GeneratedIds')
        self.assertEqual(self.properties('File')['id']['type'], 'string')

    def test_04_scoped_metadata_and_media_download_exist(self):
        method = self.method('files', 'get')
        self.assertIn(DRIVE_FILE, method['scopes'])
        self.assertTrue(method['supportsMediaDownload'])
        self.assertEqual(method['parameters']['fileId']['location'], 'path')
        self.assertEqual(self.schema['parameters']['fields']['type'], 'string')

    def test_05_binary_integrity_metadata_is_available(self):
        properties = self.properties('File')
        for key in ('sha256Checksum', 'md5Checksum', 'size'):
            with self.subTest(field=key):
                self.assertEqual(properties[key]['type'], 'string')

    def test_06_narrow_scope_can_query_account_identity(self):
        self.assertIn(DRIVE_FILE, self.method('about', 'get')['scopes'])
        self.assertEqual(self.properties('About')['user']['$ref'], 'User')
        for key in ('permissionId', 'emailAddress'):
            with self.subTest(field=key):
                self.assertEqual(self.properties('User')[key]['type'], 'string')

    def test_07_storage_quota_shape_is_available(self):
        quota = self.properties('About')['storageQuota']['properties']
        for key in ('limit', 'usage', 'usageInDrive'):
            with self.subTest(field=key):
                self.assertEqual(quota[key]['type'], 'string')
                self.assertEqual(quota[key]['format'], 'int64')

    def test_08_permission_mutation_and_readback_accept_narrow_scope(self):
        for method in ('create', 'get', 'list', 'delete'):
            with self.subTest(method=method):
                self.assertIn(DRIVE_FILE, self.method('permissions', method)['scopes'])
        for field in ('type', 'role', 'expirationTime'):
            with self.subTest(field=field):
                self.assertIn(field, self.properties('Permission'))

    def test_09_private_job_metadata_and_parent_fields_exist(self):
        properties = self.properties('File')
        self.assertEqual(properties['appProperties']['type'], 'object')
        self.assertEqual(properties['appProperties']['additionalProperties']['type'], 'string')
        self.assertEqual(properties['parents']['type'], 'array')

    def test_10_trash_and_remote_generation_can_be_inspected(self):
        properties = self.properties('File')
        self.assertEqual(properties['trashed']['type'], 'boolean')
        self.assertEqual(properties['version']['type'], 'string')
        self.assertEqual(properties['modifiedTime']['type'], 'string')


class RecordedResult(unittest.TextTestResult):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.cases = []

    def addSuccess(self, test):
        super().addSuccess(test)
        self.cases.append({'test': test.id(), 'status': 'passed'})

    def addFailure(self, test, err):
        super().addFailure(test, err)
        self.cases.append({'test': test.id(), 'status': 'failed', 'error': self._exc_info_to_string(err, test)})

    def addError(self, test, err):
        super().addError(test, err)
        self.cases.append({'test': test.id(), 'status': 'error', 'error': self._exc_info_to_string(err, test)})

    def addSubTest(self, test, subtest, err):
        super().addSubTest(test, subtest, err)
        if err is not None:
            self.cases.append({'test': subtest.id(), 'status': 'failed', 'error': self._exc_info_to_string(err, test)})


def main():
    directory = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--schema', type=Path, default=directory / 'drive-v3-discovery.json')
    parser.add_argument('--output', type=Path, default=directory / 'drive-api-contract-tests.json')
    args = parser.parse_args()
    raw = args.schema.read_bytes()
    DriveDiscoveryContractTests.schema = json.loads(raw)
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(DriveDiscoveryContractTests)
    result = unittest.TextTestRunner(verbosity=2, resultclass=RecordedResult).run(suite)
    receipt = {
        'checked_at_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'source_url': 'https://www.googleapis.com/discovery/v1/apis/drive/v3/rest',
        'schema_revision': DriveDiscoveryContractTests.schema.get('revision'),
        'schema_sha256': hashlib.sha256(raw).hexdigest(),
        'tests_run': result.testsRun,
        'status': 'passed' if result.wasSuccessful() else 'failed',
        'scope': 'Public API schema compatibility; not runtime or authenticated integration testing',
        'cases': result.cases,
        'authenticated_requests': 0,
        'uploads': 0,
        'application_executed': False,
    }
    args.output.write_text(json.dumps(receipt, indent=2) + '\n')
    if json.loads(args.output.read_text()) != receipt:
        raise RuntimeError('Saved test receipt failed read-back')
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    sys.exit(main())
