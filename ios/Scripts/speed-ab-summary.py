"""Before and after table from speed-ab.sh logs: the median of each metric
across rounds. Hitch rate is ms of hitch per second watched, lower is better."""
import re
import statistics
import sys
from pathlib import Path

out, rounds = Path(sys.argv[1]), int(sys.argv[2])
metrics = {}


def add(side, name, value):
    metrics.setdefault(name, {"before": [], "after": []})[side].append(value)


for side in ("before", "after"):
    for r in range(1, rounds + 1):
        log = out / f"perf-{side}-{r}.log"
        if not log.exists():
            continue
        text = log.read_text(errors="replace")
        for m in re.finditer(r"PERF launch first: (\d+) ms, warm median: (\d+) ms", text):
            add(side, "Launch to first frame, first run (ms)", float(m.group(1)))
            add(side, "Launch to first frame, warm median (ms)", float(m.group(2)))
        for m in re.finditer(r"PERF ([a-z ]+): hitch rate ([\d.]+) ms/s, (\d+) hitches in (\d+) frames", text):
            add(side, f"Hitch rate, {m.group(1)} (ms/s)", float(m.group(2)))
        for m in re.finditer(r"measured \[Duration \(ApplicationFirstFramePresentationResponsive\), s\] average: ([\d.]+)", text):
            add(side, "Apple launch metric, until responsive (ms)", float(m.group(1)) * 1000)
        for m in re.finditer(r"PERF missed (\S+)", text):
            add(side, f"missed {m.group(1)}", 1)


def med(v):
    return statistics.median(v) if v else None


print(f"Speed before and after, same Simulator, {rounds} interleaved rounds, medians")
print(f"{'metric':<46}{'before':>10}{'after':>10}{'change':>9}")
for name, v in metrics.items():
    if name.startswith("missed"):
        continue
    b, a = med(v["before"]), med(v["after"])
    change = f"{(a - b) / b * 100:+.0f}%" if a is not None and b else ""
    fb = f"{b:.0f}" if b is not None else "-"
    fa = f"{a:.0f}" if a is not None else "-"
    print(f"{name:<46}{fb:>10}{fa:>10}{change:>9}")
missed = sorted({n for n in metrics if n.startswith("missed")})
if missed:
    print("Steps the test couldn't find: " + ", ".join(m.split(" ", 1)[1] for m in missed))
