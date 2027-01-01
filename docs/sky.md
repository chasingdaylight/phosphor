# The planets and the stars

## The planets

The Sun, the planets, Pluto, their moons, Halley's comet, and ten asteroids and comets that you can change are built in. Each follows an ellipse, which changes slowly for the planets and moons. The Moon has its own, longer calculation.

| Body | Error in degrees, as seen from its parent |
| --- | --- |
| Mercury, Venus, the Earth | under 0.01 from 1950 to 2050 |
| Mars, Uranus | 0.03 |
| Jupiter, Saturn | 0.016 and 0.075 |
| Neptune, Pluto | 0.016 |
| The planets back to 2000 BC | about 0.35 at most |
| The Moon | 0.004, and 12 km in distance, from 1950 to 2050; 0.08 at 2000 BC |
| Larger moons of the planets, 1960 to 2040 | under 0.6 |
| Phobos and Deimos | 0.06 at worst |
| Hyperion, Himalia, Elara, Lysithea, Nereid | 0.8 to 1.4 at worst |
| Ananke, Carme, Pasiphae, Sinope, which orbit Jupiter backward | 3 to 6 at worst |

Halley's comet is right only around its return of 1986. Show dates are used as they are, without the minute or so between clock time and the time used for the planets.

### The planet editor

File, Planet editor changes `asteroid1` to `asteroid5` and `comet1` to `comet5`, which shows can use like any other body. At first, `asteroid1` is Eris, `asteroid2` Sedna, and `comet2` Hyakutake. Each has:

- the Julian date of its numbers;
- inclination, ascending node, and longitude of perihelion in degrees, on the ecliptic of J2000;
- semi-major axis in AU, orbital period in tropical years (365.2422 days), and eccentricity;
- mean longitude at that date, in degrees;
- the parent body, usually the Sun;
- radius in meters, which is not used for drawing yet, and notes.

OK saves them in `planets.csv` next to the program. `phosphor play` and the Blender add-on use them too.

## The stars

The 9,096 stars with an HR number, those correlating to the Bright Star Catalogue, are built in, with names for some 2,000 of them. A show can draw them all with `stars`, and go to or face a single star by:

- name: `goto object sirius`. A show file saved as UTF-8 can also use Chinese, Japanese, or Korean names; the command window takes plain letters only.
- catalog number (`bs`, `hr`, `hd`, `sao`, `gc`): `goto object bs 4295` or `bs4295`.
- letter or number in a constellation: `goto object tau cet`, `face object epsilon eridani`, `goto object 61 cyg`.

If an object has the same name as a star, the star comes first.

### Other star catalogs

The built-in stars come from the SAO catalog and other sources that fit the MIT license, listed in [the table](../src/data/sources.csv), [the notes](../src/data/sources.md), and Help, About, Sources. Positions are good to about an arc second. Most distances are only estimates, which shows when a show flies among the stars; see [the errors](#errors-of-the-built-in-stars).

For other data, choose a catalog in File, Settings, then press Download, or Browse for a file that you have:

| Catalog | Terms | Files that Phosphor reads |
| --- | --- | --- |
| HYG | CC BY-SA 4.0 | `hyg_v44.csv` and the versions since 3 |
| Gaia DR3 | ESA, not for commercial use | A `.csv` of `gaia_source` from the Gaia archive; it lacks the brightest stars |
| Hipparcos | ESA, not for commercial use | `hip_main.dat`, or a tab-separated table of I/239/hip_main from VizieR |
| Yale Bright Star, 5th edition, as in the Digistar II | None stated | `bsc5.dat` or `catalog` from VizieR V/50 |

Files can be packed with gzip (`.gz`). Phosphor contains none of these catalogs: you get them from their publishers, and their terms bind you. A theater that sells tickets should ask ESA before it uses Gaia or Hipparcos.

Downloads go to `%LOCALAPPDATA%\phosphor\stars`. Servers are tried in order until one sends a proper file. If the built-in servers have moved, set others in `site_info`:

```sh
setenv PHOSPHOR_STARS_HYG_MIRRORS 'https://example.org/hyg.csv.gz https://example.com/hyg.csv'
```

The 9,096 stars and their names stay the same with any catalog. Positions, motions, magnitudes, spectral types, and well-measured distances come from the catalog, and from the built-in table where it has none. A new choice applies from the next start of a show.

### Errors of the built-in stars

The `_error` columns of [the star table](../src/data/stars.csv) compare each star with Hipparcos (ESA), and Help, Statistics sums them up. `tools/star_table/errors.py` makes them.

Hipparcos may not be used commercially, so its values are not in Phosphor and cannot be worked out from these columns. A column has only the lowest step that the error does not exceed, or the last step for anything larger, and not the direction. A cell is empty where Hipparcos has no value, or no sure distance.

- `angles_error`: between the two positions in the year 2000, at most 1, 2, 5, 10, 25, or 50 arc seconds.
- `distance_error`, `magnitude_error`, and `motion_error`: at most 5, 10, 25, 50, 100, 250, or 1,000 percent of the distance, the light, and the motion across the sky. The motion is `vx`, `vy`, and `vz` together, without the part toward or away from the Sun, which Hipparcos did not measure.
- `error_score`: 0 if all are on the lowest step, 100 if all are on the highest. Distance and magnitude count 30 percent each, motion 25, and angles 15; missing ones are left out.

A large error for a double or variable star need not be a mistake: the two may mean another part of the pair, or another time.
