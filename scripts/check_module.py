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
        offset += size
    if offset != 32 + cmdsize or not found:
        raise ValueError("Missing module install name or inconsistent command sizes")


if __name__ == "__main__":
    check(pathlib.Path(sys.argv[1]).read_bytes())
    print("Module structure: arm64 dylib, expected install name. Runtime not tested.")
