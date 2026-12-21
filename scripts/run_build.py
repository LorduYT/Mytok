"""Preserve compiler/test output as an artifact; never change normal build status."""
import argparse
import json
import pathlib
import subprocess
import sys


def run(command, root, report_only=False):
    root = pathlib.Path(root).resolve()
    destination = root / "build"
    destination.mkdir(parents=True, exist_ok=True)
    lines = []
    try:
        process = subprocess.Popen(command, cwd=root, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
        with process.stdout:
            for line in process.stdout:
                print(line, end="", flush=True)
                lines.append(line)
        status = process.wait()
    except OSError as error:
        status = 127
        lines.append("Could not start build command: " + type(error).__name__ + ". Check that bash is installed.\n")
    output = "".join(lines)
    stage = "before first build stage"
    for line in lines:
        if line.startswith("BUILD_STAGE: "):
            stage = line[len("BUILD_STAGE: "):].strip()
    state = "OK" if status == 0 else "FAILED"
    header = ("Gorilla Glass module build diagnostic\nBuild status: " + state +
              "\nProcess exit code: " + str(status) + "\nLast stage: " + stage +
              "\nScope: module compilation and checks. The full workflow packages Mytok-unsigned.ipa in a separate next step. Device behavior is not tested.\n\n")
    report = destination / "build-diagnostic.txt"
    report.write_text(header + output, encoding="utf-8")
    (destination / "build-diagnostic.json").write_text(json.dumps({
        "build_status": state, "exit_code": status, "last_stage": stage,
        "report_only": report_only, "device_tested": False
    }, indent=2) + "\n", encoding="utf-8")
    print("\nBuild result: " + state + "; report: build/build-diagnostic.txt")
    if report_only:
        print("Diagnostic collection completed. A successful diagnostic workflow means the report was saved; inspect Build status inside it.")
        return 0
    return status if status >= 0 else 1


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-only", action="store_true",
                        help="Only for diagnostic workflow: success means report saved, not module built")
    options = parser.parse_args()
    root = pathlib.Path(__file__).resolve().parents[1]
    return run(["bash", "scripts/build.sh"], root, options.report_only)


if __name__ == "__main__":
    sys.exit(main())
