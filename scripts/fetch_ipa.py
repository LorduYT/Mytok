"""Read an input IPA from BASE_IPA_PATH or a secret HTTPS BASE_IPA_URL."""
import hashlib
import json
import os
import pathlib
import shutil
import sys
import urllib.request
import urllib.parse


def main():
    target = pathlib.Path("build/base.ipa")
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists():
        raise ValueError("build/base.ipa already exists; choose a fresh build directory")
    source = os.environ.get("BASE_IPA_PATH")
    url = os.environ.get("BASE_IPA_URL", "")
    try:
        if source:
            shutil.copyfile(source, target)
        else:
            if urllib.parse.urlsplit(url).scheme.lower() != "https":
                raise ValueError("Set BASE_IPA_PATH or a secret HTTPS BASE_IPA_URL")
            with urllib.request.urlopen(url, timeout=90) as response, target.open("xb") as output:
                if urllib.parse.urlsplit(response.geturl()).scheme.lower() != "https":
                    raise ValueError("HTTPS download redirected to a different protocol")
                total = 0
                while True:
                    chunk = response.read(1024 * 1024)
                    if not chunk:
                        break
                    total += len(chunk)
                    if total > 1024 * 1024 * 1024:
                        raise ValueError("Input IPA exceeds 1 GiB limit")
                    output.write(chunk)
        config = json.loads(pathlib.Path("config/build.json").read_text(encoding="utf-8"))
        hasher = hashlib.sha256()
        with target.open("rb") as stream:
            for block in iter(lambda: stream.read(1024 * 1024), b""):
                hasher.update(block)
        digest = hasher.hexdigest()
        if digest != config["original_ipa_sha256"]:
            raise ValueError("Downloaded IPA differs from the original supplied file")
    except Exception:
        target.unlink(missing_ok=True)
        raise
    print("Input IPA downloaded/copied and SHA-256 verified. URL is not logged.")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # URL errors can contain private signed download URLs. Do not echo them.
        print("Input preparation failed (" + type(error).__name__ + "). Check the input path/secret URL and file identity.", file=sys.stderr)
        sys.exit(1)
