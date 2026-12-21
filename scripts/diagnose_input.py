"""Collect a downloadable report; this workflow does not claim to build an IPA."""
import sys
import fetch_ipa


def main():
    status = fetch_ipa.main()
    if not fetch_ipa.DIAGNOSTIC_PATH.is_file():
        print("Diagnostic report was not created.", file=sys.stderr)
        return 1
    print("Diagnostic collection complete. Input check: " + ("OK" if status == 0 else "FAILED"))
    print("Download input-diagnostic.txt. No module or modified IPA was built.")
    # Success here means a diagnostic report was produced, not that input passed.
    return 0


if __name__ == "__main__":
    sys.exit(main())
