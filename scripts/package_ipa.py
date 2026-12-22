"""Add our own load command and dylib to an exact, pinned input build.

The result requires ordinary sideload signing. This script neither signs the
application nor bypasses signature enforcement. It does not modify DarkTik.
"""
import argparse
import hashlib
import json
import os
import pathlib
import plistlib
import struct
import tempfile
import zipfile

from check_module import check as check_module


def load_commands(data):
    if len(data) < 32:
        raise ValueError("Truncated Mach-O header")
    magic, cpu, subtype, kind, count, size, flags, reserved = struct.unpack_from("<8I", data)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x0100000C, 2):
        raise ValueError("Expected thin arm64 MH_EXECUTE")
    if count > 4096 or size > len(data) - 32:
        raise ValueError("Invalid Mach-O command bounds")
    offset = 32
    commands = []
    for _ in range(count):
        if offset + 8 > 32 + size:
            raise ValueError("Truncated load command")
        cmd, length = struct.unpack_from("<II", data, offset)
        if length < 8 or length % 8 or offset + length > 32 + size:
            raise ValueError("Invalid load command size")
        commands.append((offset, cmd, length))
        offset += length
    if offset != 32 + size:
        raise ValueError("Inconsistent sizeofcmds")
    return commands, offset


def inject_load_command(original, library):
    commands, end = load_commands(original)
    first_data = len(original)
    for offset, cmd, size in commands:
        if cmd in (0x21, 0x2C):
            if size < 20:
                raise ValueError("Truncated encryption info")
            if struct.unpack_from("<I", original, offset + 16)[0]:
                raise ValueError("Encrypted executable is unsupported")
        if cmd in (0xC, 0x80000018, 0x8000001F):
            if size < 24:
                raise ValueError("Truncated dylib command")
            start = struct.unpack_from("<I", original, offset + 8)[0]
            if not 24 <= start < size:
                raise ValueError("Invalid dylib name offset")
            existing = original[offset + start:offset + size].split(b"\0", 1)[0]
            if existing == library.encode("utf-8"):
                raise ValueError("Module is already injected")
        if cmd == 0x19:
            if size < 72:
                raise ValueError("Truncated segment command")
            count = struct.unpack_from("<I", original, offset + 64)[0]
            if count > (size - 72) // 80:
                raise ValueError("Section list outside segment command")
            for index in range(count):
                section = offset + 72 + 80 * index
                length = struct.unpack_from("<Q", original, section + 40)[0]
                position = struct.unpack_from("<I", original, section + 48)[0]
                flags = struct.unpack_from("<I", original, section + 64)[0] & 0xFF
                if position and length and flags not in (1, 0xC, 0x12):
                    if position < end or position + length > len(original):
                        raise ValueError("Invalid section file bounds")
                    first_data = min(first_data, position)
    if first_data == len(original):
        raise ValueError("No file-backed sections found")
    name = library.encode("utf-8") + b"\0"
    if b"\0" in name[:-1] or not name.startswith(b"@rpath/"):
        raise ValueError("Invalid library name")
    command_size = (24 + len(name) + 7) & ~7
    if end + command_size > first_data or any(original[end:end + command_size]):
        raise ValueError("No verified zero-filled header padding for load command")
    result = bytearray(original)
    command = struct.pack("<6I", 0xC, command_size, 24, 0, 0, 0) + name
    command += bytes(command_size - len(command))
    result[end:end + command_size] = command
    count, old_size = struct.unpack_from("<II", result, 16)
    struct.pack_into("<II", result, 16, count + 1, old_size + command_size)
    load_commands(result)
    return bytes(result)


def validate_archive(archive):
    seen = set()
    for member in archive.infolist():
        name = member.filename
        path = pathlib.PurePosixPath(name)
        if (name in seen or name.startswith("/") or "\\" in name or
                ".." in path.parts or ":" in name or member.flag_bits & 1):
            raise ValueError("Unsafe, duplicate or encrypted ZIP member")
        seen.add(name)


def package(base, module, output, config_path):
    base, module, output = map(pathlib.Path, (base, module, output))
    if base.resolve() == output.resolve() or output.exists() or output.with_suffix(".json").exists():
        raise ValueError("Output must be a new file, separate from the input")
    config = json.loads(pathlib.Path(config_path).read_text(encoding="utf-8"))
    library = module.read_bytes()
    check_module(library)
    root = config["bundle_root"]
    report = {"input": base.name, "version": config["version"], "build": config["build"],
              "module_sha256": hashlib.sha256(library).hexdigest(),
              "signing": "UNSIGNED: re-sign the entire app and embedded code before installation",
              "runtime_tested": False, "member_sha256": {}}
    output.parent.mkdir(parents=True, exist_ok=True)
    handle, temporary = tempfile.mkstemp(prefix=".gorilla-", suffix=".ipa", dir=output.parent)
    os.close(handle)
    try:
        with zipfile.ZipFile(base) as archive:
            validate_archive(archive)
            info = plistlib.loads(archive.read(root + "Info.plist"))
            expected = {"CFBundleIdentifier": config["bundle_identifier"],
                        "CFBundleShortVersionString": config["version"], "CFBundleVersion": config["build"],
                        "CFBundleExecutable": "TikTok"}
            if any(info.get(k) != v for k, v in expected.items()):
                raise ValueError("Input app identity does not match the measured build")
            for name, digest in config["member_sha256"].items():
                measured = hashlib.sha256(archive.read(root + name)).hexdigest()
                if measured != digest:
                    raise ValueError("Input binary hash mismatch: " + name)
                report["member_sha256"][name] = measured
            module_name = root + "Frameworks/GorillaGlass.dylib"
            if module_name in archive.namelist():
                raise ValueError("Input already contains GorillaGlass")
            modified = inject_load_command(archive.read(root + "TikTok"), config["load_path"])
            if not isinstance(info.get("NSFaceIDUsageDescription"), str) or not info["NSFaceIDUsageDescription"].strip():
                info["NSFaceIDUsageDescription"] = "Разблокировка TikTok через Face ID в Ghost Mode."
            info["CFBundleDisplayName"] = "Startok"
            modified_plist = plistlib.dumps(info, fmt=plistlib.FMT_BINARY, sort_keys=False)
            with zipfile.ZipFile(temporary, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as target:
                for member in archive.infolist():
                    if "/_CodeSignature/" in member.filename:
                        continue
                    data = modified if member.filename == root + "TikTok" else archive.read(member)
                    if member.filename == root + "Info.plist":
                        data = modified_plist
                    target.writestr(member, data)
                entry = zipfile.ZipInfo(module_name)
                entry.compress_type = zipfile.ZIP_DEFLATED
                entry.create_system = 3
                entry.external_attr = 0o100755 << 16
                target.writestr(entry, library)
            with zipfile.ZipFile(temporary) as check:
                if check.testzip() is not None:
                    raise ValueError("Output ZIP CRC validation failed")
                if check.read(module_name) != library or check.read(root + "TikTok") != modified:
                    raise ValueError("Output readback mismatch")
                if check.read(root + "Info.plist") != modified_plist:
                    raise ValueError("Output Info.plist readback mismatch")
        os.replace(temporary, output)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    report["output_sha256"] = hashlib.sha256(output.read_bytes()).hexdigest()
    report_path = output.with_suffix(".json")
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("Created unsigned package:", output)
    print("Report:", report_path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--ipa", required=True)
    parser.add_argument("--module", default="build/GorillaGlass.dylib")
    parser.add_argument("--output", default="build/TikTok-GorillaGlass-unsigned.ipa")
    parser.add_argument("--config", default="config/build.json")
    arguments = parser.parse_args()
    package(arguments.ipa, arguments.module, arguments.output, arguments.config)
