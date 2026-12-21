"""Exercise actionable input errors and verify that private URLs stay private."""
import contextlib
import hashlib
import io
import json
import pathlib
import sys
import tempfile
import unittest
import urllib.error
import zipfile
from unittest.mock import patch

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
import fetch_ipa


class Response(io.BytesIO):
    def __init__(self, data, content_type="application/octet-stream"):
        super().__init__(data)
        self.headers = {"Content-Type": content_type}

    def geturl(self):
        return "https://example.invalid/private?token=DO_NOT_LOG"


class FetchTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = pathlib.Path(self.temp.name)
        self.target = self.root / "build" / "base.ipa"
        self.config = self.root / "config.json"
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w") as archive:
            archive.writestr("test-fixture", b"not an executable")
        self.data = stream.getvalue()
        self.config.write_text(json.dumps({"original_ipa_sha256": hashlib.sha256(self.data).hexdigest()}))
        self.env = {"BASE_IPA_URL": "https://example.invalid/private?token=DO_NOT_LOG"}

    def prepare(self, env=None, data=None, content_type="application/octet-stream"):
        return fetch_ipa.prepare(self.target, self.config, self.env if env is None else env,
            lambda *args, **kwargs: Response(self.data if data is None else data, content_type))

    def test_missing_variable(self):
        with self.assertRaisesRegex(fetch_ipa.InputError, "MISSING_INPUT"):
            self.prepare(env={})

    def test_invalid_or_quoted_url(self):
        for value in ("http://example.invalid/x", '"https://example.invalid/x"', "https://[", "https://"):
            with self.subTest(value=value), self.assertRaisesRegex(fetch_ipa.InputError, "INVALID_URL"):
                self.prepare(env={"BASE_IPA_URL": value})

    def test_html_response(self):
        with self.assertRaisesRegex(fetch_ipa.InputError, "HTML_PAGE"):
            self.prepare(data=b"<html>login</html>", content_type="text/html; charset=utf-8")
        self.assertFalse(self.target.exists())
        self.assertEqual(list(self.target.parent.glob(".input-*")), [])

    def test_non_zip_response(self):
        with self.assertRaisesRegex(fetch_ipa.InputError, "NOT_IPA"):
            self.prepare(data=b"not an archive")

    def test_wrong_hash(self):
        self.config.write_text(json.dumps({"original_ipa_sha256": "0" * 64}))
        with self.assertRaisesRegex(fetch_ipa.InputError, "HASH_MISMATCH"):
            self.prepare()
        self.assertFalse(self.target.exists())

    def test_valid_download_with_whitespace(self):
        self.prepare(env={"BASE_IPA_URL": "  " + self.env["BASE_IPA_URL"] + "\n"})
        self.assertEqual(self.target.read_bytes(), self.data)

    def test_valid_local_file(self):
        source = self.root / "source.ipa"
        source.write_bytes(self.data)
        self.prepare(env={"BASE_IPA_PATH": str(source)})
        self.assertEqual(source.read_bytes(), self.data)
        self.assertEqual(self.target.read_bytes(), self.data)

    def test_missing_local_file(self):
        with self.assertRaisesRegex(fetch_ipa.InputError, "LOCAL_FILE_MISSING"):
            self.prepare(env={"BASE_IPA_PATH": str(self.root / "missing.ipa")})

    def test_existing_file_is_preserved(self):
        self.target.parent.mkdir()
        self.target.write_bytes(b"existing")
        with self.assertRaisesRegex(fetch_ipa.InputError, "EXISTING_FILE"):
            self.prepare()
        self.assertEqual(self.target.read_bytes(), b"existing")

    def test_http_and_unexpected_errors_do_not_leak_url(self):
        for error in (urllib.error.HTTPError(self.env["BASE_IPA_URL"], 403, "DO_NOT_LOG", {}, None),
                      ValueError("DO_NOT_LOG")):
            with self.subTest(error=type(error).__name__):
                output = io.StringIO()
                with patch.object(fetch_ipa, "prepare", side_effect=error), contextlib.redirect_stderr(output):
                    self.assertEqual(fetch_ipa.main(), 1)
                self.assertNotIn("DO_NOT_LOG", output.getvalue())
                self.assertNotIn("example.invalid", output.getvalue())


if __name__ == "__main__":
    unittest.main()
