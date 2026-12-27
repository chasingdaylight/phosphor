"""How far each star of the table is from where Hipparcos (ESA) has it.

Hipparcos may not be used commercially, so none of it may go into the table,
nor anything that it could be had back from. Therefore, an error is only given

- without a sign, so that it does not say on which side the true value is,
- as the lowest of a few steps that it does not exceed, and the lowest step
  is many times as wide as Hipparcos is exact,
- for a place and for a motion as a whole, not for each of their parts.

The score is made from these steps, not from the errors. All this is measured
when the table is done: nothing here may change a value of it.
"""
import math

from . import distances, sources

# The steps, in arc seconds and in percent. What exceeds the last has the last.
ARC_SECONDS = 1, 2, 5, 10, 25, 50
PERCENT = 5, 10, 25, 50, 100, 250, 1000
# Column: its steps, and how much it counts in the score.
COLUMNS = {
    "angles_error": (ARC_SECONDS, 0.15),
    "distance_error": (PERCENT, 0.3),
    "magnitude_error": (PERCENT, 0.3),
    "motion_error": (PERCENT, 0.25),
}
SCORE = "error_score"
HEADER = [*COLUMNS, SCORE]

# From the epoch of Hipparcos to 2000, in years.
SINCE = 8.75
# A star is the same if it is not farther off than this, in arc seconds.
NEAR = 72
# A parallax must be this many times its error to tell a distance.
SURE = 5


def measured(cache, stars):
    """The cells of HEADER by HD number, for stars with their `ra`, `dec`,
    motion to the `east` and the `north`, `magnitude` and `distance`. Empty
    where Hipparcos has no value."""
    new = {row["HIP"]: row for row in sources.fetch(cache, "hipparcos-new")}
    entries = {}
    for row in sources.fetch(cache, "hipparcos"):
        if row["HD"] and row["HIP"] in new:
            entries.setdefault(int(row["HD"]), []).append(
                new[row["HIP"]] | {"Vmag": row["Vmag"]})
    return {hd: cells(star, entries.get(hd, [])) for hd, star in stars.items()}


def cells(star, entries):
    nearest = min(((apart(star, entry), entry) for entry in entries),
                  key=lambda it: it[0], default=(math.inf, None))
    if nearest[0] > NEAR:
        return [""] * len(HEADER)
    errors = {"angles_error": nearest[0]} | percent(star, nearest[1])
    steps = {name: step(errors[name], COLUMNS[name][0])
             for name in COLUMNS if name in errors}
    return [*(COLUMNS[name][0][steps[name]] if name in steps else ""
              for name in COLUMNS), score(steps)]


def apart(star, entry):
    """Arc seconds between the places in 2000."""
    north = float(entry["DErad"]) + SINCE * float(entry["pmDE"]) / 3.6e6
    shrink = math.cos(math.radians(north))
    east = (float(entry["RArad"])
            + SINCE * float(entry["pmRA"]) / 3.6e6 / shrink)
    across = (star["ra"] - east + 180) % 360 - 180
    return 3600 * math.hypot(across * shrink, star["dec"] - north)


def percent(star, entry):
    found = {}
    parallax = float(entry["Plx"])
    if parallax > SURE * float(entry["e_Plx"]):
        true = 1000 * distances.LIGHT_YEARS_PER_PARSEC / parallax
        found["distance_error"] = 100 * abs(star["distance"] / true - 1)
    if entry["Vmag"]:
        fainter = star["magnitude"] - float(entry["Vmag"])
        # Percent of the light.
        found["magnitude_error"] = 100 * abs(10 ** (-0.4 * fainter) - 1)
    east, north = float(entry["pmRA"]) / 1000, float(entry["pmDE"]) / 1000
    if true := math.hypot(east, north):
        found["motion_error"] = 100 * math.hypot(
            star["east"] - east, star["north"] - north) / true
    return found


def step(error, steps):
    """The index of the lowest step that the error does not exceed."""
    return next((i for i, most in enumerate(steps) if error <= most),
                len(steps) - 1)


def score(steps):
    """From 0, all on the lowest step, to 100, all on the highest."""
    weight = {name: COLUMNS[name][1] for name in steps}
    total = sum(weight[name] * index / (len(COLUMNS[name][0]) - 1)
                for name, index in steps.items())
    return round(100 * total / sum(weight.values()))
