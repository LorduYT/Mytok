"""Reconstruct the exact bundled input IPA from browser-uploadable parts."""
import argparse
import hashlib
import json
import os
import pathlib
import re
import sys
import tempfile
import zipfile

MAX_PART_SIZE = 20 * 1024 * 1024
MAX_IPA_SIZE = 1024 * 1024 * 1024


def file_hash(path):
    value = hashlib.sha256()
    with pathlib.Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def restore(parts_dir, output, config_path):
    parts_dir, output = pathlib.Path(parts_dir), pathlib.Path(output)
    manifest_path = parts_dir / "manifest.json"
    if not manifest_path.is_file():
        raise ValueError("Missing input/base/manifest.json. Upload the input/ folder from the complete archive.")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    config = json.loads(pathlib.Path(config_path).read_text(encoding="utf-8"))
    expected_hash = config["original_ipa_sha256"]
    if manifest.get("format") != 1 or manifest.get("sha256") != expected_hash:
        raise ValueError("Bundled input manifest does not match the measured source IPA")
    size = manifest.get("size")
    if type(size) is not int or not 0 < size <= MAX_IPA_SIZE:
        raise ValueError("Invalid bundled IPA size")
    parts = manifest.get("parts")
    if not isinstance(parts, list) or not 0 < len(parts) <= 64:
        raise ValueError("Invalid bundled part count")
    total = 0
    for index, part in enumerate(parts):
        if not isinstance(part, dict):
            raise ValueError("Invalid part manifest entry")
        if part.get("file") != "base.ipa.part" + str(index).zfill(3):
            raise ValueError("Part names or ordering are invalid")
        count = part.get("size")
        digest = part.get("sha256")
        if type(count) is not int or not 0 < count <= MAX_PART_SIZE:
            raise ValueError("Invalid part size")
        if not isinstance(digest, str) or re.fullmatch(r"[0-9a-f]{64}", digest) is None:
            raise ValueError("Invalid part hash")
        source = parts_dir / part["file"]
        if not source.is_file() or source.is_symlink():
            raise ValueError("Missing input part: " + part["file"] + ". Upload all files from input/base/.")
        if source.stat().st_size != count:
            raise ValueError("Part size mismatch: " + part["file"] + ". Check that Git LFS pointer text was not uploaded instead of binary data.")
        total += count
    if total != size:
        raise ValueError("Part sizes do not match the expected IPA size")
    if output.exists():
        if output.is_file() and output.stat().st_size == size and file_hash(output) == expected_hash:
            print("Exact input IPA already restored and verified:", output)
            return output
        raise ValueError("An unrelated output file already exists; it was not changed")
    output.parent.mkdir(parents=True, exist_ok=True)
    handle, temporary = tempfile.mkstemp(prefix=".restore-", suffix=".ipa", dir=output.parent)
    os.close(handle)
    staged = pathlib.Path(temporary)
    try:
        combined = hashlib.sha256()
        with staged.open("wb") as destination:
            for part in parts:
                part_hash = hashlib.sha256()
                copied = 0
                with (parts_dir / part["file"]).open("rb") as source:
                    for block in iter(lambda: source.read(1024 * 1024), b""):
                        copied += len(block)
                        if copied > part["size"]:
                            raise ValueError("Input part changed during reconstruction")
                        part_hash.update(block)
                        combined.update(block)
                        destination.write(block)
                if copied != part["size"] or part_hash.hexdigest() != part["sha256"]:
                    raise ValueError("Input part hash mismatch: " + part["file"])
        if combined.hexdigest() != expected_hash:
            raise ValueError("Reconstructed IPA hash mismatch")
        if not zipfile.is_zipfile(staged):
            raise ValueError("Reconstructed input is not a ZIP/IPA")
        if output.exists():
            raise ValueError("Another process created the output; existing file was not changed")
        staged.replace(output)
    finally:
        staged.unlink(missing_ok=True)
    print("Restored exact input IPA:", output)
    print("Parts:", len(parts), "Bytes:", size, "SHA-256:", expected_hash)
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--parts", default="input/base")
    parser.add_argument("--output", default="build/base.ipa")
    parser.add_argument("--config", default="config/build.json")
    options = parser.parse_args()
    try:
        restore(options.parts, options.output, options.config)
    except (OSError, ValueError, KeyError, TypeError) as error:
        print("INPUT_RESTORE_FAILED: " + str(error), file=sys.stderr)
        sys.exit(1)
