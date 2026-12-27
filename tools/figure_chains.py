"""Writes src/data/figures.txt from a file that the figure editor saved.

usage: python tools/figure_chains.py figures.json src/data/figures.txt

Figures that the saved file does not have stay as they are.
"""
import collections
import json
import sys
from pathlib import Path

from figures import sets

# A chain is no longer than this; a new one goes on where it ends.
LONGEST = 10


def called(stars, hr):
    """A name by which the star is found: its letter, its number or HR."""
    star = stars.by_hr[hr]
    where = star["constellation"].lower()
    for word in (star["bayer"] and sets.GREEK[int(star["bayer"]) - 1],
                 star["flamsteed"]):
        if word and stars.find(f"{word} {where}") is star:
            return f"{word} {where}"
    return f"hr {hr}"


def chained(lines):
    """Chains that have each of the lines once."""
    beside = collections.defaultdict(set)
    for a, b in lines:
        beside[a].add(b)
        beside[b].add(a)
    chains = []
    while beside:
        # From an end that must be one, if there is any.
        at = min(beside, key=lambda it: (len(beside[it]) % 2 == 0, it))
        chain = [at]
        while beside.get(at):
            to = min(beside[at], key=lambda it: (len(beside[it]) == 1, it))
            for one, other in ((at, to), (to, at)):
                beside[one].remove(other)
                if not beside[one]:
                    del beside[one]
            chain.append(to)
            at = to
        chains += [chain[i:i + LONGEST]
                   for i in range(0, len(chain) - 1, LONGEST - 1)]
    return chains


def main():
    stars = sets.Stars()
    saved = json.loads(Path(sys.argv[1]).read_text("utf-8"))["lines"]
    output = Path(sys.argv[2])
    head, rows = [], {}
    for line in output.read_text("utf-8").splitlines():
        if ": " in line and line[0] != "#":
            rows.setdefault(line.split(": ")[0], []).append(line)
        elif not rows:
            head.append(line)
    if unknown := set(saved) - set(rows):
        sys.exit(f"figures that Phosphor does not have: {sorted(unknown)}")
    for figure, lines in saved.items():
        rows[figure] = [
            f"{figure}: " + ", ".join(called(stars, hr) for hr in chain)
            for chain in chained([it["stars"] for it in lines])]
    text = head + [line for those in rows.values() for line in those]
    output.write_text("\n".join(text) + "\n", "utf-8", newline="\n")
    print(f"{len(saved)} figures, "
          f"{sum(len(it) for it in saved.values())} lines")


if __name__ == "__main__":
    main()
