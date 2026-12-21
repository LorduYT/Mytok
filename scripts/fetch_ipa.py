"""Read an input IPA from BASE_IPA_PATH or a secret HTTPS BASE_IPA_URL."""
import hashlib
import json
import os
import pathlib
import shutil
import sys
import urllib.request
import urllib.parse
import urllib.error
import zipfile
import tempfile


class InputError(Exception):
    """Explicitly safe, URL-free diagnostic."""


DIAGNOSTIC_PATH = pathlib.Path("build/input-diagnostic.txt")


def finish(message, status):
    text = "Input status: " + ("OK" if status == 0 else "FAILED") + "\n" + message + "\n"
    print(message, file=sys.stdout if status == 0 else sys.stderr)
    try:
        DIAGNOSTIC_PATH.parent.mkdir(parents=True, exist_ok=True)
        DIAGNOSTIC_PATH.write_text(text, encoding="utf-8")
    except OSError:
        print("Could not save input-diagnostic.txt. Check build storage permissions.", file=sys.stderr)
        return 1
    return status


def prepare(target="build/base.ipa", config_path="config/build.json", environ=None, opener=None):
    env = os.environ if environ is None else environ
    opener = urllib.request.urlopen if opener is None else opener
    target = pathlib.Path(target)
    if target.exists():
        raise InputError("EXISTING_FILE: output already exists. Start a fresh build; existing files were not changed.")
    source = env.get("BASE_IPA_PATH", "").strip()
    url = env.get("BASE_IPA_URL", "").strip()
    if not source:
        if not url:
            raise InputError("MISSING_INPUT: BASE_IPA_URL is empty or unavailable. Add it to the ipa_input environment group in Codemagic and allow this app to access that group. Alternatively set BASE_IPA_PATH to a file on the build machine.")
        try:
            parsed = urllib.parse.urlsplit(url)
            valid = parsed.scheme.lower() == "https" and bool(parsed.hostname)
        except ValueError:
            valid = False
        if not valid:
            raise InputError("INVALID_URL: BASE_IPA_URL must be a complete HTTPS download URL without surrounding quotes. Its value has not been logged.")
    try:
        config = json.loads(pathlib.Path(config_path).read_text(encoding="utf-8"))
        expected = config["original_ipa_sha256"]
        if not isinstance(expected, str) or len(expected) != 64 or any(c not in "0123456789abcdef" for c in expected):
            raise ValueError()
    except (OSError, ValueError, KeyError, TypeError):
        raise InputError("INVALID_CONFIG: config/build.json must contain the measured original_ipa_sha256.") from None
    target.parent.mkdir(parents=True, exist_ok=True)
    handle, temporary = tempfile.mkstemp(prefix=".input-", suffix=".ipa", dir=target.parent)
    os.close(handle)
    staged = pathlib.Path(temporary)
    try:
        if source:
            if not pathlib.Path(source).is_file():
                raise InputError("LOCAL_FILE_MISSING: BASE_IPA_PATH must refer to a file on the build machine. A Windows path does not exist on the Codemagic Mac.")
            shutil.copyfile(source, staged)
        else:
            with opener(url, timeout=90) as response:
                if urllib.parse.urlsplit(response.geturl()).scheme.lower() != "https":
                    raise InputError("UNSAFE_REDIRECT: download ended outside HTTPS. Use a direct HTTPS file link.")
                if "text/html" in response.headers.get("Content-Type", "").lower():
                    raise InputError("HTML_PAGE: the link returned a web page, not an IPA. Use a direct download link that works without browser login.")
                with staged.open("wb") as output:
                    total = 0
                    while True:
                        chunk = response.read(1024 * 1024)
                        if not chunk:
                            break
                        total += len(chunk)
                        if total > 1024 * 1024 * 1024:
                            raise InputError("INPUT_TOO_LARGE: download exceeds the 1 GiB limit.")
                        output.write(chunk)
        if not zipfile.is_zipfile(staged):
            raise InputError("NOT_IPA: input is not a ZIP/IPA archive. Check for an expired link, a login page or an incomplete download.")
        hasher = hashlib.sha256()
        with staged.open("rb") as stream:
            for block in iter(lambda: stream.read(1024 * 1024), b""):
                hasher.update(block)
        digest = hasher.hexdigest()
        if digest != expected:
            raise InputError("HASH_MISMATCH: input differs from the original IPA. Expected SHA-256=" + expected + "; received SHA-256=" + digest + ". Upload the exact original file; keep the build identity check enabled.")
        if target.exists():
            raise InputError("EXISTING_FILE: another process created the output. Existing files were not changed.")
        staged.replace(target)
    finally:
        staged.unlink(missing_ok=True)
    print("Input IPA downloaded/copied and SHA-256 verified. URL is not logged.")


def main():
    try:
        prepare()
    except InputError as error:
        return finish("Input preparation failed: " + str(error), 1)
    except urllib.error.HTTPError as error:
        return finish("Input preparation failed: HTTP " + str(error.code) + ". Check link expiry, access permissions and login requirements. URL is not logged.", 1)
    except urllib.error.URLError:
        return finish("Input preparation failed: NETWORK_ERROR. Check HTTPS host, TLS and network access. URL is not logged.", 1)
    except OSError:
        return finish("Input preparation failed: FILE_OR_NETWORK_ERROR. Check storage, file access and connectivity. Paths and URL are not logged.", 1)
    except Exception as error:
        return finish("Input preparation failed: unexpected " + type(error).__name__ + ". URL and exception details are not logged.", 1)
    return finish("Input IPA downloaded/copied and SHA-256 verified. This is not a compilation or device test.", 0)


if __name__ == "__main__":
    sys.exit(main())
