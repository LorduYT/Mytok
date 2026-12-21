"""Test restoration and final-artifact gating with explicitly synthetic fixtures."""
import hashlib
import io
import json
import pathlib
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
from restore_input import restore
from confirm_ipa import confirm
from package_ipa import package
import test_packaging as fixtures


def split_fixture(data, parts_dir, config_path):
    parts_dir.mkdir(parents=True)
    midpoint = len(data) // 2
    entries = []
    for index, content in enumerate((data[:midpoint], data[midpoint:])):
        name = "base.ipa.part" + str(index).zfill(3)
        (parts_dir / name).write_bytes(content)
        entries.append({"file": name, "size": len(content), "sha256": hashlib.sha256(content).hexdigest()})
    digest = hashlib.sha256(data).hexdigest()
    manifest = {"format": 1, "size": len(data), "sha256": digest, "parts": entries}
    (parts_dir / "manifest.json").write_text(json.dumps(manifest))
    value = json.loads(config_path.read_text()) if config_path.exists() else {}
    value["original_ipa_sha256"] = digest
    config_path.write_text(json.dumps(value))
    return manifest


class RestoreTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = pathlib.Path(temporary.name)
        self.parts = self.root / "input/base"
        self.output = self.root / "build/base.ipa"
        self.config = self.root / "config.json"
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w") as archive:
            archive.writestr("test-fixture", b"synthetic ZIP data")
        self.data = stream.getvalue()
        self.manifest = split_fixture(self.data, self.parts, self.config)

    def test_exact_restore_and_idempotent_retry(self):
        restore(self.parts, self.output, self.config)
        self.assertEqual(self.output.read_bytes(), self.data)
        restore(self.parts, self.output, self.config)

    def test_missing_part_has_clear_error(self):
        (self.parts / "base.ipa.part001").unlink()
        with self.assertRaisesRegex(ValueError, "Missing input part"):
            restore(self.parts, self.output, self.config)
        self.assertFalse(self.output.exists())

    def test_corrupted_part_is_rejected_and_temporary_file_removed(self):
        path = self.parts / "base.ipa.part000"
        path.write_bytes(b"!" * path.stat().st_size)
        with self.assertRaisesRegex(ValueError, "part hash mismatch"):
            restore(self.parts, self.output, self.config)
        self.assertFalse(self.output.exists())
        self.assertEqual(list(self.output.parent.glob(".restore-*")), [])

    def test_manifest_path_traversal_is_rejected(self):
        self.manifest["parts"][0]["file"] = "../outside"
        (self.parts / "manifest.json").write_text(json.dumps(self.manifest))
        with self.assertRaisesRegex(ValueError, "names or ordering"):
            restore(self.parts, self.output, self.config)

    def test_unrelated_existing_output_is_not_overwritten(self):
        self.output.parent.mkdir()
        self.output.write_bytes(b"user file")
        with self.assertRaisesRegex(ValueError, "unrelated output"):
            restore(self.parts, self.output, self.config)
        self.assertEqual(self.output.read_bytes(), b"user file")

    def test_wrong_total_size_is_rejected(self):
        self.manifest["size"] += 1
        (self.parts / "manifest.json").write_text(json.dumps(self.manifest))
        with self.assertRaisesRegex(ValueError, "Part sizes"):
            restore(self.parts, self.output, self.config)


class FinalIpaTests(unittest.TestCase):
    def test_restore_package_and_confirm_entire_synthetic_pipeline(self):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            original, module, config = fixtures.PackageTests().create_fixture(directory)
            data = original.read_bytes()
            parts = root / "input/base"
            split_fixture(data, parts, config)
            restored = root / "build/base.ipa"
            restore(parts, restored, config)
            output = root / "build/Mytok-unsigned.ipa"
            package(restored, module, output, config)
            confirm(output, module, config)
            self.assertTrue(output.is_file())

    def test_diagnostic_reports_cannot_count_as_a_finished_ipa(self):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            (root / "build-diagnostic.txt").write_text("Build status: OK")
            with self.assertRaisesRegex(ValueError, "Final IPA or compiled module is missing"):
                confirm(root / "missing.ipa", root / "missing.dylib", root / "missing.json")

    def test_changed_final_ipa_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            original, module, config = fixtures.PackageTests().create_fixture(directory)
            output = pathlib.Path(directory) / "result.ipa"
            package(original, module, output, config)
            with output.open("ab") as stream:
                stream.write(b"changed")
            with self.assertRaisesRegex(ValueError, "hash does not match"):
                confirm(output, module, config)


if __name__ == "__main__":
    unittest.main()
