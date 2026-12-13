import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from retouch_model import verified_asset


class ModelIntegrityTests(unittest.TestCase):
    def test_valid_cached_asset_needs_no_network(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/"weight.bin"; path.write_bytes(b"known model")
            with patch("retouch_model.subprocess.run") as network:
                self.assertEqual(verified_asset(path,hashlib.sha256(b"known model").hexdigest(),"https://example.invalid/model"),path)
                network.assert_not_called()

    def test_corrupted_cache_is_preserved_and_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/"weight.bin"; path.write_bytes(b"corrupt")
            with patch("retouch_model.subprocess.run") as network, self.assertRaises(RuntimeError):
                verified_asset(path,hashlib.sha256(b"known model").hexdigest(),"https://example.invalid/model")
            self.assertEqual(path.read_bytes(),b"corrupt"); network.assert_not_called()

    def test_symlink_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder)/"original"; target.write_bytes(b"known model")
            path = Path(folder)/"weight.bin"; path.symlink_to(target)
            with patch("retouch_model.subprocess.run") as network, self.assertRaises(RuntimeError):
                verified_asset(path,hashlib.sha256(b"known model").hexdigest(),"https://example.invalid/model")
            self.assertEqual(target.read_bytes(),b"known model"); network.assert_not_called()

    def test_wrong_download_never_becomes_a_model_asset(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/"weight.bin"
            def wrong_download(argv, **kwargs):
                Path(argv[argv.index("--output")+1]).write_bytes(b"wrong model")
                return subprocess.CompletedProcess(argv,0)
            with patch("retouch_model.subprocess.run",side_effect=wrong_download), self.assertRaises(RuntimeError):
                verified_asset(path,hashlib.sha256(b"known model").hexdigest(),"https://example.invalid/model")
            self.assertFalse(path.exists())
            self.assertEqual(len(list(Path(folder).glob("*.download-*"))),1)


if __name__ == "__main__":
    unittest.main()
