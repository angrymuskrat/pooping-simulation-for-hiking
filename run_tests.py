import argparse
import os
import signal
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent
FAST = "pose golden balance optimizer pelvis flight terrain anthro ui".split()
FULL = ["evaluation", "reliability", "presentation", "profiles", "series", "views"]
ERRORS = ("SCRIPT ERROR", "Parse Error", "Assertion failed")


def roots(root):
    yield root
    try:
        common = subprocess.check_output(
            ["git", "rev-parse", "--git-common-dir"], cwd=root, text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
    except (OSError, subprocess.CalledProcessError):
        return
    main = (root / common).resolve().parent
    if main != root.resolve():
        yield main


def find_godot(explicit: str | None, root: Path) -> Path:
    path = explicit if explicit is not None else os.getenv("GODOT")
    if path is not None:
        if Path(path).is_file():
            return Path(path).resolve()
        sys.exit(f"Godot не найден ({path}). Проверьте --godot.")
    for base in roots(root):
        for exe in (base / ".tools/engine").glob("*console.exe"):
            if exe.is_file():
                return exe.resolve()
    sys.exit("Укажите путь к Godot через --godot или GODOT.")


def run_one(cmd: list[str], timeout: float) -> tuple[bool, str]:
    try:
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                encoding="utf-8", errors="replace", start_new_session=os.name != "nt")
    except OSError as exc:
        return False, str(exc)
    try:
        log, _ = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        if os.name == "nt":
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        else:
            os.killpg(proc.pid, signal.SIGKILL)
        proc.kill()
        return False, proc.communicate()[0] + f"\ntimeout ({timeout} s)"
    return proc.returncode == 0 and not any(e in log for e in ERRORS), log


def reference(timeout):
    for base in roots(ROOT):
        python = base / ".venv/Scripts/python.exe"
        if python.is_file() and run_one([str(python), "-c", "import scipy"], timeout)[0]:
            return run_one([str(python), "test_reference.py"], timeout)
    return None, "нет SciPy"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot")
    parser.add_argument("--full", action="store_true")
    parser.add_argument("tests", nargs="*")
    args = parser.parse_args()
    names = set(args.tests or FAST + (FULL if args.full else []))
    unknown = names.difference(FAST, FULL, ["strength"])
    if unknown:
        sys.exit("Неизвестные тесты: " + ", ".join(sorted(unknown)))
    godot = find_godot(args.godot, ROOT)
    os.chdir(ROOT)
    Path("build").mkdir(exist_ok=True)
    timeout = 900 if args.full or names.difference(FAST) else 60

    def execute(name):
        start = time.monotonic()
        if name == "reference":
            ok, log = reference(900)
        else:
            cmd = [str(godot), "--path", "sim", "--log-file", str(ROOT / f"build/{name}.log")]
            if name != "views":
                cmd.append("--headless")
            cmd += ["--import"] if name == "import" else ["--script", f"../test_{name}.gd"]
            budget = 900 if name in ("import", "optimizer", "ui") else timeout
            ok, log = run_one(cmd, 14400 if name == "strength" else budget)
        status = "пропущен" if ok is None else "PASS" if ok else "FAIL"
        print(f"{name:16}{status:12}{time.monotonic()-start:7.2f}", flush=True)
        if not ok:
            print("\n".join(log.splitlines()[-20:]), flush=True)
        return ok is not False

    print("Тест            Результат   Секунды")
    if not Path("sim/.godot").is_dir() and not execute("import"):
        return 1
    with ThreadPoolExecutor(max_workers=max(1, min(8, (os.cpu_count() or 1) // 2))) as pool:
        jobs = {name: pool.submit(execute, name) for name in FAST if name in names}
        if "balance" in jobs and jobs["balance"].result():
            jobs["reference"] = pool.submit(execute, "reference")
        results = [job.result() for job in jobs.values()]
    for name in FULL + ["strength"]:
        if name in names:
            results.append(execute(name))
    return int(not all(results))


if __name__ == "__main__":
    sys.exit(main())
