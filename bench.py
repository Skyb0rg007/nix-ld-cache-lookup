import argparse
import os
import random
import statistics
import subprocess
import sys
import time
from pathlib import Path

share = Path(__file__).resolve().parent.parent / "share" / "nix-cache-lookup-bench"
available = sorted(int(p.name) for p in (share / "programs").iterdir())

parser = argparse.ArgumentParser(
    description="Time programs that need more and more libraries, with and without the plugin."
)
parser.add_argument("counts", nargs="*", type=int, default=available,
                    help=f"library counts to run (default: {' '.join(map(str, available))})")
parser.add_argument("-r", "--runs", type=int, default=1000, help="runs of each variant (default: 1000)")
parser.add_argument("--csv", type=Path, help="also write the medians to this file")
args = parser.parse_args()

missing = set(args.counts) - set(available)
if missing:
    sys.exit(f"not built: {sorted(missing)}; override counts in bench.nix")

env = {k: v for k, v in os.environ.items()
       if not k.startswith("LD_") and k != "NIX_LD_CACHE_DEBUG"}
plugin = str((share / "plugin.so").resolve())
null = str(share / "null.so")

# Name, program, extra environment
variants = [
    ("plain", "plain", {}),
    ("null", "plain", {"LD_AUDIT": null}),
    ("LD_AUDIT", "plain", {"LD_AUDIT": plugin}),
    ("DT_AUDIT", "tagged", {}),
    ("absolute", "absolute", {}),
]

devnull = os.open(os.devnull, os.O_WRONLY)


def run(prog, env):
    start = time.perf_counter_ns()
    pid = os.posix_spawn(prog, [prog], env, file_actions=[
        (os.POSIX_SPAWN_DUP2, devnull, 1),
        (os.POSIX_SPAWN_DUP2, devnull, 2),
    ])
    _, status = os.waitpid(pid, 0)
    elapsed = time.perf_counter_ns() - start
    if status:
        sys.exit(f"{prog} failed")
    return elapsed


def failed_lookups(prog):
    log = subprocess.run([prog], env={**env, "LD_DEBUG": "libs"}, check=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True).stderr
    return log.count("trying file=") - log.count("find library=")


names = [name for name, _, _ in variants]
print(f"{'libs':>5} {'failed':>7} {'plain':>9}" + "".join(f" {n:>18}" for n in names[1:]))
print(f"{'':>5} {'lookups':>7} {'median':>9}" + f" {'vs plain':>18}" * (len(names) - 1))

rows = []
for n in args.counts:
    commands = [(name, str(share / "programs" / str(n) / prog), {**env, **extra}) for name, prog, extra in variants]
    times = {name: [] for name in names}
    for _ in range(args.runs // 10):
        for _, prog, e in commands:
            run(prog, e)
    for _ in range(args.runs):
        random.shuffle(commands)
        for name, prog, e in commands:
            times[name].append(run(prog, e))

    medians = {name: statistics.median(t) / 1000 for name, t in times.items()}
    failed = failed_lookups(str(share / "programs" / str(n) / "plain"))
    rows.append((n, failed, medians))

    base = medians["plain"]
    line = f"{n:>5} {failed:>7} {base:>7.0f}us"
    for name in names[1:]:
        d = medians[name] - base
        line += f" {d:>+7.0f}us ({d / base:>+6.1%})"
    print(line, flush=True)

print()
for name in ["LD_AUDIT", "DT_AUDIT"]:
    # The smallest count from which on the plugin always wins
    wins = None
    for n, failed, medians in reversed(rows):
        if medians[name] >= medians["plain"]:
            break
        wins = (n, failed)
    if wins is None:
        print(f"{name}: never faster than plain")
    elif wins[0] == rows[0][0]:
        print(f"{name}: faster than plain at every count")
    else:
        print(f"{name}: faster than plain from {wins[0]} libraries ({wins[1]} failed lookups) on")

if args.csv:
    with args.csv.open("w") as f:
        f.write("libs,failed_lookups," + ",".join(f"{n}_us" for n in names) + "\n")
        for n, failed, medians in rows:
            f.write(f"{n},{failed}," + ",".join(f"{medians[name]:.1f}" for name in names) + "\n")
