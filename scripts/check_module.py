"""Check the produced module's architecture and load commands, not its behavior."""
import pathlib
import struct
import sys


def check(data):
    if len(data) < 32:
        raise ValueError("Truncated module")
    magic, cpu, subtype, kind, ncmds, cmdsize, flags, reserved = struct.unpack_from("<8I", data)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x0100000C, 6):
        raise ValueError("Expected an arm64 MH_DYLIB")
    if ncmds > 4096 or 32 + cmdsize > len(data):
        raise ValueError("Invalid load-command bounds")
    offset = 32
    found = False
    first_section = len(data)
    has_signature_command = False
    for _ in range(ncmds):
        if offset + 8 > 32 + cmdsize:
            raise ValueError("Truncated load command")
        cmd, size = struct.unpack_from("<II", data, offset)
        if size < 8 or size % 8 or offset + size > 32 + cmdsize:
            raise ValueError("Invalid load command")
        if cmd == 0xD:
            if size < 24:
                raise ValueError("Truncated LC_ID_DYLIB")
            name_offset = struct.unpack_from("<I", data, offset + 8)[0]
            if not 24 <= name_offset < size:
                raise ValueError("Invalid install name offset")
            name = data[offset + name_offset:offset + size].split(b"\0", 1)[0]
            found = name == b"@rpath/GorillaGlass.dylib"
        if cmd == 0x19:
            if size < 72:
                raise ValueError("Truncated segment command")
            count = struct.unpack_from("<I", data, offset + 64)[0]
            if count > (size - 72) // 80:
                raise ValueError("Section list outside segment command")
            for index in range(count):
                section = offset + 72 + 80 * index
                length = struct.unpack_from("<Q", data, section + 40)[0]
                position = struct.unpack_from("<I", data, section + 48)[0]
                kind = struct.unpack_from("<I", data, section + 64)[0] & 0xFF
                if position and length and kind not in (1, 0xC, 0x12):
                    if position < 32 + cmdsize or position + length > len(data):
                        raise ValueError("Invalid file-backed section bounds")
                    first_section = min(first_section, position)
        if cmd == 0x1D:
            if size != 16:
                raise ValueError("Invalid code-signature command")
            position, length = struct.unpack_from("<II", data, offset + 8)
            if not length or position < 32 + cmdsize or position + length > len(data):
                raise ValueError("Invalid code-signature storage bounds")
            has_signature_command = True
        offset += size
    if offset != 32 + cmdsize or not found:
        raise ValueError("Missing module install name or inconsistent command sizes")
    if first_section == len(data):
        raise ValueError("Module has no file-backed sections")
    if not has_signature_command:
        if first_section - offset < 16 or any(data[offset:offset + 16]):
            raise ValueError("No room for a code-signature load command. Re-link with -Wl,-headerpad,0x4000 before signing.")


if __name__ == "__main__":
    check(pathlib.Path(sys.argv[1]).read_bytes())
    print("Module structure: arm64 dylib, expected install name, signature-command space available. Signing and runtime still require verification.")
