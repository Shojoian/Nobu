#!/usr/bin/env python3
"""Lists the failed tests in an xcodebuild log, and the tests that started and never finished (a hang)."""
import re
import sys

STARTED = re.compile(r"Test Case '(-\[.+?\])' started|◇ Test (?!run |case )(.+?) started\.")
ENDED = re.compile(r"Test Case '(-\[.+?\])' (passed|failed|skipped)|[✔✘➜] Test (.+?) (?:with \d+ test cases? )?(passed|failed|skipped|recorded)")


def report(text):
    started, finished, failed = {}, set(), []
    for line in text.splitlines():
        begin = STARTED.search(line)
        if begin:
            started[begin.group(1) or begin.group(2)] = True
            continue
        end = ENDED.search(line)
        if end:
            name, outcome = end.group(1) or end.group(3), end.group(2) or end.group(4)
            if outcome == "recorded":
                failed.append(line.strip())
                continue
            finished.add(name)
            if outcome == "failed":
                failed.append(line.strip())
        elif ": error: " in line or "Fatal error" in line or "Restarting after" in line:
            failed.append(line.strip())
    hung = [name for name in started if name not in finished]
    lines = [f"started {len(started)}, finished {len(finished)}, failure lines {len(failed)}, unfinished {len(hung)}"]
    lines += [f"UNFINISHED {name}" for name in hung]
    lines += list(dict.fromkeys(failed))
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    with open(sys.argv[1], encoding="utf-8", errors="replace") as log:
        sys.stdout.write(report(log.read()))
