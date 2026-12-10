import hashlib
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from script import verify_container


class ContainerReceiptTest(unittest.TestCase):
    def test_decodes_diagnostics_without_changing_log_bytes(self):
        raw_log = b"fixture diagnostic: caf\xe9\nRan 2 tests in 0.01s\nOK\n"

        def fake_run(arguments, **options):
            if arguments[1] == "run":
                options["stdout"].buffer.write(raw_log)
            return subprocess.CompletedProcess(arguments, 0, stdout="", stderr="")

        with tempfile.TemporaryDirectory() as directory, patch.object(
            verify_container.subprocess, "run", side_effect=fake_run
        ):
            output = Path(directory)
            try:
                result = verify_container.run_container(
                    "python-fixture", "fixture-image", ["python3"], output, output, expected_tests=2
                )
            except UnicodeDecodeError:
                self.fail("A non-UTF-8 diagnostic prevented reading a container receipt")
            self.assertEqual(result["result"], "PASS")
            self.assertEqual(result["executedTests"], 2)
            self.assertEqual(result["cleanup"], "removed")
            self.assertEqual((output / result["log"]).read_bytes(), raw_log)
            self.assertEqual(result["logSha256"], hashlib.sha256(raw_log).hexdigest())


if __name__ == "__main__":
    unittest.main()
