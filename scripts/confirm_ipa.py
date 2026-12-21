"""Fail the full workflow unless a real packaged app and its module are present."""
import hashlib
import json
import pathlib
import zipfile

from check_module import check


def confirm(output="build/Mytok-unsigned.ipa", module="build/GorillaGlass.dylib", config_path="config/build.json"):
    output, module = pathlib.Path(output), pathlib.Path(module)
    if not output.is_file() or not module.is_file():
        raise ValueError("Final IPA or compiled module is missing; a compiler report is not an IPA")
    config = json.loads(pathlib.Path(config_path).read_text(encoding="utf-8"))
    report = json.loads(output.with_suffix(".json").read_text(encoding="utf-8"))
    value = hashlib.sha256()
    with output.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(block)
    if value.hexdigest() != report.get("output_sha256"):
        raise ValueError("Final IPA hash does not match the packaging report")
    library = module.read_bytes()
    check(library)
    with zipfile.ZipFile(output) as archive:
        if archive.read(config["bundle_root"] + "Frameworks/GorillaGlass.dylib") != library:
            raise ValueError("Final IPA does not contain the compiled interface module")
        if config["bundle_root"] + "TikTok" not in archive.namelist():
            raise ValueError("Final IPA is missing the app executable")
    print("IPA_BUILD_COMPLETE:", output)
    print("Final IPA bytes:", output.stat().st_size)
    print("SHA-256:", value.hexdigest())
    print("Unsigned app archive: re-sign before installing. Not verified on an iPhone.")


if __name__ == "__main__":
    confirm()
