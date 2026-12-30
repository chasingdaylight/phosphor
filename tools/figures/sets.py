"""The star table, as tools/figure_chains.py reads it."""
import csv
from pathlib import Path

DATA = Path(__file__).parents[2] / "src/data"
GREEK = """alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu
nu xi omicron pi rho sigma tau upsilon phi chi psi omega""".split()


def table(name):
    with open(DATA / name, encoding="utf-8", newline="") as file:
        return list(csv.DictReader(it for it in file if it[0] != "#"))


class Stars:
    def __init__(self):
        self.all = table("stars.csv")
        for star in self.all:
            star["hr"] = int(star["hr"])
            star["mag"] = float(star["vmag"])
        self.by_hr = {it["hr"]: it for it in self.all}

    def find(self, name):
        """As `Stars.find` in src/sky/Stars.zig reads names."""
        word, where = name.split()
        if word == "hr":
            return self.by_hr[int(where)]
        column, value = (("bayer", str(GREEK.index(word) + 1))
                         if word in GREEK else ("flamsteed", word))
        found = [it for it in self.all if it[column] == value
                 and it["constellation"].lower() == where]
        return min(found, key=lambda it: it["mag"], default=None)
