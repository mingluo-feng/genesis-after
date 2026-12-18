"""Run the public regression suite in disposable Godot profiles."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
CASES = {
    "smoke": "SIM PASS",
    "economy": "ECONOMY PASS",
    "history": "HISTORY PASS",
    "world_browser": "WORLD BROWSER PASS",
    "work_flow": "WORK FLOW PASS",
    "work_map": "WORK MAP PASS",
    "sample_worlds": "SAMPLE WORLDS PASS",
}


def run(engine, case, window):
    with TemporaryDirectory(prefix="genesis-test-") as tmp:
        env = os.environ.copy()
        for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            env[key] = tmp
        if sys.platform == "darwin":
            env["HOME"] = tmp
        env.pop("WORK_EXCHANGE", None)
        env.pop("WORK_RECEIVE", None)
        mode = ["--resolution", "1440x900"] if window else ["--headless"]
        command = [engine, *mode, "--path", str(ROOT), "--script", f"tests/{case}.gd"]
        print(f"Running {case}", flush=True)
        try:
            result = subprocess.run(
                command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                text=True, encoding="utf-8", errors="replace", timeout=600,
            )
        except subprocess.TimeoutExpired:
            raise SystemExit(f"{case} timed out") from None
        output = result.stdout
        if result.returncode or CASES[case] not in output or "SCRIPT ERROR:" in output:
            print(output, file=sys.stderr)
            raise SystemExit(f"{case} failed")
        print(CASES[case], flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN") or shutil.which("godot"))
    parser.add_argument("--window", action="store_true", help="Run with a graphics window")
    parser.add_argument("cases", nargs="*", help=", ".join(CASES))
    args = parser.parse_args()
    if not args.godot:
        parser.error("Set GODOT_BIN, pass --godot or add godot to PATH")
    unknown = set(args.cases) - CASES.keys()
    if unknown:
        parser.error("Unknown tests: " + ", ".join(sorted(unknown)))
    for case in args.cases or ["smoke"]:
        run(args.godot, case, args.window)


if __name__ == "__main__":
    main()
