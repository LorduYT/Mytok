"""Synthetic Mach-O fixtures test the packager, not TikTok runtime behavior."""
import io
import pathlib
import struct
import sys
import unittest
import zipfile
import hashlib
import json
import plistlib
import tempfile
from types import SimpleNamespace

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
from package_ipa import inject_load_command, load_commands, validate_archive, package
from check_module import check


def executable():
    # All numbers here belong to a synthetic fixture, not to a game/app build.
    result = bytearray(1024)
    struct.pack_into("<8I", result, 0, 0xFEEDFACF, 0x0100000C, 0, 2, 1, 152, 0, 0)
    struct.pack_into("<II16sQQQQIIII", result, 32, 0x19, 152, b"__TEXT", 0, 1024, 0, 1024, 5, 5, 1, 0)
    struct.pack_into("<16s16sQQIIIIIIII", result, 104, b"__text", b"__TEXT", 512, 16, 512, 2, 0, 0, 0, 0, 0, 0)
    result[512:528] = bytes(range(16))
    return bytes(result)


def module_fixture(signing_room=True):
    name = b"@rpath/GorillaGlass.dylib\0"
    size = (24 + len(name) + 7) & ~7
    data = bytearray(1024)
    struct.pack_into("<8I", data, 0, 0xFEEDFACF, 0x0100000C, 0, 6, 2, 152 + size, 0, 0)
    struct.pack_into("<II16sQQQQIIII", data, 32, 0x19, 152, b"__TEXT", 0, 1024, 0, 1024, 5, 5, 1, 0)
    position = 512 if signing_room else 32 + 152 + size
    struct.pack_into("<16s16sQQIIIIIIII", data, 104, b"__text", b"__TEXT", position, 16, position, 2, 0, 0, 0, 0, 0, 0)
    command = struct.pack("<6I", 0xD, size, 24, 0, 0, 0) + name + bytes(size - 24 - len(name))
    data[184:184 + size] = command
    data[position:position + 16] = b"\xc0\x03\x5f\xd6" * 4  # Synthetic fixture, never installed.
    return bytes(data)


class InjectionTests(unittest.TestCase):
    def test_insertion_preserves_file_length_and_section_bytes(self):
        original = executable()
        modified = inject_load_command(original, "@rpath/GorillaGlass.dylib")
        self.assertEqual(len(modified), len(original))
        self.assertEqual(modified[512:], original[512:])
        self.assertEqual(len(load_commands(modified)[0]), 2)
        self.assertIn(b"@rpath/GorillaGlass.dylib\0", modified[184:512])

    def test_rejects_duplicate_injection(self):
        modified = inject_load_command(executable(), "@rpath/GorillaGlass.dylib")
        with self.assertRaisesRegex(ValueError, "already injected"):
            inject_load_command(modified, "@rpath/GorillaGlass.dylib")

    def test_rejects_nonzero_padding(self):
        data = bytearray(executable())
        data[190] = 1
        with self.assertRaisesRegex(ValueError, "padding"):
            inject_load_command(data, "@rpath/GorillaGlass.dylib")

    def test_rejects_insufficient_padding(self):
        data = bytearray(executable())
        struct.pack_into("<I", data, 104 + 48, 192)
        with self.assertRaisesRegex(ValueError, "padding"):
            inject_load_command(data, "@rpath/GorillaGlass.dylib")

    def test_rejects_bad_command_size(self):
        data = bytearray(executable())
        struct.pack_into("<I", data, 36, 7)
        with self.assertRaises(ValueError):
            inject_load_command(data, "@rpath/GorillaGlass.dylib")

    def test_rejects_section_outside_file(self):
        data = bytearray(executable())
        struct.pack_into("<I", data, 104 + 48, 100000)
        with self.assertRaisesRegex(ValueError, "section file bounds"):
            inject_load_command(data, "@rpath/GorillaGlass.dylib")

    def test_rejects_encrypted_executable(self):
        data = bytearray(executable())
        struct.pack_into("<II", data, 16, 2, 176)
        struct.pack_into("<6I", data, 184, 0x2C, 24, 512, 16, 1, 0)
        with self.assertRaisesRegex(ValueError, "Encrypted executable"):
            inject_load_command(data, "@rpath/GorillaGlass.dylib")

    def test_rejects_truncated_headers(self):
        for size in (0, 10, 31, 33, 100):
            with self.subTest(size=size), self.assertRaises(ValueError):
                inject_load_command(executable()[:size], "@rpath/GorillaGlass.dylib")

    def test_rejects_invalid_library_path(self):
        with self.assertRaises(ValueError):
            inject_load_command(executable(), "/tmp/module.dylib")


class ArchiveTests(unittest.TestCase):
    def test_rejects_unsafe_member_names(self):
        for name in ("../outside", "/absolute", "Payload\\bad", "C:/outside"):
            with self.subTest(name=name):
                # ZipInfo normalizes backslashes on Windows during fixture
                # creation. Supply raw member names to exercise the validator.
                archive = SimpleNamespace(infolist=lambda: [SimpleNamespace(filename=name, flag_bits=0)])
                with self.assertRaises(ValueError):
                    validate_archive(archive)

    def test_accepts_regular_members(self):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w") as archive:
            archive.writestr("Payload/TikTok.app/Info.plist", b"x")
        stream.seek(0)
        with zipfile.ZipFile(stream) as archive:
            validate_archive(archive)


class ModuleTests(unittest.TestCase):
    def test_rejects_executable_as_module(self):
        with self.assertRaises(ValueError):
            check(executable())

    def test_accepts_expected_module_id(self):
        check(module_fixture())

    def test_rejects_module_without_code_signature_command_space(self):
        with self.assertRaisesRegex(ValueError, "No room for a code-signature"):
            check(module_fixture(signing_room=False))


class PackageTests(unittest.TestCase):
    def create_fixture(self, directory, face_id_description=None):
        root = pathlib.Path(directory)
        base, module, config = root / "fixture.ipa", root / "fixture.dylib", root / "config.json"
        info = {"CFBundleIdentifier": "test.synthetic", "CFBundleVersion": "1",
                "CFBundleShortVersionString": "1.0", "CFBundleExecutable": "TikTok"}
        if face_id_description is not None:
            info["NSFaceIDUsageDescription"] = face_id_description
        binary = executable()
        with zipfile.ZipFile(base, "w") as archive:
            archive.writestr("Payload/TikTok.app/Info.plist", plistlib.dumps(info))
            archive.writestr("Payload/TikTok.app/TikTok", binary)
            archive.writestr("Payload/TikTok.app/keep.txt", b"preserved resource")
        module.write_bytes(module_fixture())
        config.write_text(json.dumps({"bundle_root": "Payload/TikTok.app/", "bundle_identifier": "test.synthetic",
            "version": "1.0", "build": "1", "load_path": "@rpath/GorillaGlass.dylib",
            "member_sha256": {"TikTok": hashlib.sha256(binary).hexdigest()}}), encoding="utf-8")
        return base, module, config

    def test_complete_synthetic_package_and_report(self):
        with tempfile.TemporaryDirectory() as directory:
            base, module, config = self.create_fixture(directory)
            before = base.read_bytes()
            output = pathlib.Path(directory) / "result.ipa"
            package(base, module, output, config)
            self.assertEqual(base.read_bytes(), before)
            with zipfile.ZipFile(output) as archive:
                self.assertIn("NSFaceIDUsageDescription", plistlib.loads(archive.read("Payload/TikTok.app/Info.plist")))
                self.assertEqual(plistlib.loads(archive.read("Payload/TikTok.app/Info.plist"))["CFBundleDisplayName"], "Startok")
                self.assertEqual(archive.read("Payload/TikTok.app/keep.txt"), b"preserved resource")
                self.assertEqual(archive.read("Payload/TikTok.app/Frameworks/GorillaGlass.dylib"), module.read_bytes())
                self.assertEqual(len(load_commands(archive.read("Payload/TikTok.app/TikTok"))[0]), 2)
            report = json.loads(output.with_suffix(".json").read_text())
            self.assertFalse(report["runtime_tested"])
            self.assertEqual(report["output_sha256"], hashlib.sha256(output.read_bytes()).hexdigest())

    def test_hash_mismatch_leaves_no_output(self):
        with tempfile.TemporaryDirectory() as directory:
            base, module, config = self.create_fixture(directory)
            value = json.loads(config.read_text())
            value["member_sha256"]["TikTok"] = "0" * 64
            config.write_text(json.dumps(value))
            output = pathlib.Path(directory) / "result.ipa"
            with self.assertRaisesRegex(ValueError, "hash mismatch"):
                package(base, module, output, config)
            self.assertFalse(output.exists())
            self.assertEqual(list(pathlib.Path(directory).glob(".gorilla-*")), [])

    def test_existing_face_id_purpose_string_is_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            base, module, config = self.create_fixture(directory, "Existing application purpose")
            output = pathlib.Path(directory) / "result.ipa"
            package(base, module, output, config)
            with zipfile.ZipFile(output) as archive:
                info = plistlib.loads(archive.read("Payload/TikTok.app/Info.plist"))
                self.assertEqual(info["NSFaceIDUsageDescription"], "Existing application purpose")

    def test_refuses_to_overwrite_an_existing_output(self):
        with tempfile.TemporaryDirectory() as directory:
            base, module, config = self.create_fixture(directory)
            output = pathlib.Path(directory) / "result.ipa"
            output.write_bytes(b"existing user file")
            with self.assertRaisesRegex(ValueError, "new file"):
                package(base, module, output, config)
            self.assertEqual(output.read_bytes(), b"existing user file")


if __name__ == "__main__":
    unittest.main()
