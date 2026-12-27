"""Check the pinned sample reader without network access."""
import hashlib
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import call, patch

import corpus

NAME = "MrTango/rispy/tests/a sample.ris"
DATA = b"\xef\xbb\xbfTY  - JOUR\r\nTI  - Sample\r\nER  -\r\n"
DIGEST = hashlib.sha256(DATA).hexdigest()


class SampleTests(unittest.TestCase):
    def test_download_failure_retries_the_same_commit_and_path(self):
        rev = corpus.REVISIONS["MrTango/rispy"]
        with patch.object(corpus, "get", side_effect=[subprocess.CalledProcessError(22, "curl"), DATA]) as get:
            self.assertEqual(corpus.read_sample(NAME, DIGEST), DATA)
        self.assertEqual(get.call_args_list, [
            call(f"https://raw.githubusercontent.com/MrTango/rispy/{rev}/tests/a%20sample.ris"),
            call(f"https://api.github.com/repos/MrTango/rispy/contents/tests/a%20sample.ris?ref={rev}",
                 accept="application/vnd.github.raw+json"),
        ])

    def test_checksum_failure_at_either_source_is_final(self):
        for replies in ([b"changed"], [subprocess.CalledProcessError(22, "curl"), b"changed"]):
            with patch.object(corpus, "get", side_effect=replies) as get:
                with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                    corpus.read_sample(NAME, DIGEST)
                self.assertEqual(get.call_count, len(replies))

    def test_cache_is_read_only_and_never_falls_back_to_network(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(corpus, "get") as get:
            cache = Path(folder)
            path = cache / Path(NAME).name
            with self.assertRaises(FileNotFoundError):
                corpus.read_sample(NAME, DIGEST, cache)
            path.write_bytes(DATA)
            self.assertEqual(corpus.read_sample(NAME, DIGEST, cache), DATA)
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                corpus.read_sample(NAME, "0" * 64, cache)
            self.assertEqual(path.read_bytes(), DATA)
            get.assert_not_called()


if __name__ == "__main__":
    unittest.main()
