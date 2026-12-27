# The planets and the stars

## The planets

The Sun, the planets, Pluto, their moons, Halley's comet, and ten asteroids and comets of your own are built in; nothing has to be set up. Each goes on an ellipse, which for the planets and the moons changes slowly with time; the Moon has its own, longer calculation.

| Body | How far off, in degrees, as seen from what it goes around |
| --- | --- |
| Mercury, Venus, the Earth | under 0.01 from 1950 to 2050 |
| Mars, Uranus | 0.03 |
| Jupiter, Saturn | 0.016 and 0.075 |
| Neptune, Pluto | 0.016 |
| The planets back to 2000 BC | about 0.35 at most |
| The Moon | 0.004, and 12 km in distance, from 1950 to 2050; 0.08 at 2000 BC |
| The planets' larger moons, 1960 to 2040 | under 0.6 |
| Phobos and Deimos | 0.06 at worst |
| Hyperion, Himalia, Elara, Lysithea, Nereid | 0.8 to 1.4 at worst |
| Ananke, Carme, Pasiphae, Sinope, which go around Jupiter backward | 3 to 6 at worst |

Halley's comet is right only around its return of 1986. A show's date is taken as it is, without the minute or so by which clocks and the planets' own time differ.

### The planet editor

File, Planet editor changes the ten bodies of your own, `asteroid1` to `asteroid5` and `comet1` to `comet5`, which shows can go to and draw like any other. `asteroid1` is Eris, `asteroid2` Sedna and `comet2` Hyakutake until you change them. Each has:

- the Julian date its numbers are for;
- inclination, ascending node and longitude of perihelion in degrees, on the ecliptic of J2000;
- semi-major axis in AU, the length of its year in tropical years (365.2422 days), and eccentricity;
- mean longitude at that date, in degrees;
- the body it goes around, usually the Sun;
- its radius in meters, which nothing is drawn by yet, and notes.

They are kept in `planets.csv` next to the program, which is written when you first press OK; `phosphor play` and the Blender add-on use them too.

## The stars

The star field, the 9,096 stars of the Bright Star Catalogue, and the names of some 2,000 of them are built in. Besides drawing `stars`, a show can go to a star or face it, by:

- its name: `goto object sirius`; in a show file saved as UTF-8 also in Chinese, Japanese or Korean (the command window takes plain letters only);
- its number in a catalog (`bs`, `hr`, `hd`, `sao`, `gc`): `goto object bs 4295` or `bs4295`;
- its letter or number in a constellation: `goto object tau cet`, `face object epsilon eridani`, `goto object 61 cyg`.

A star comes before an object of the same name there.

### Other star catalogs

The built-in stars are made from the SAO catalog and other sources that fit the MIT license: [the table](../src/data/sources.csv) lists them, with [notes](../src/data/sources.md), and so does Help, About, Sources. Their places are good to about an arc second, but most distances are only estimated, which shows when a show flies among the stars. File, Settings offers other catalogs. Choose one, and press Download, or Browse for a file that you have:

| Catalog | Terms | Files that Phosphor reads |
| --- | --- | --- |
| HYG | CC BY-SA 4.0 | `hyg_v44.csv` and the versions since 3 |
| Gaia DR3 | ESA, not for commercial use | A `.csv` of `gaia_source` from the Gaia archive; it lacks the brightest stars |
| Hipparcos | ESA, not for commercial use | `hip_main.dat`, or a table of I/239/hip_main from VizieR with tabs between the values |
| Yale Bright Star, 5th edition, the Digistar II's own | None stated | `bsc5.dat` or `catalog` from VizieR V/50 |

Each may be packed with gzip (`.gz`). Phosphor contains none of them: you get them from their publishers, and their terms bind you. A theater that sells tickets should ask ESA before it uses Gaia or Hipparcos.

A download goes to the `stars` folder in `%LOCALAPPDATA%\phosphor` and tries one server after another until one sends a proper file. If the built-in servers have moved, set others in `site_info`:

```sh
setenv PHOSPHOR_STARS_HYG_MIRRORS 'https://example.org/hyg.csv.gz https://example.com/hyg.csv'
```

Whichever is chosen, the stars stay the same 9,096 with the same names. They take the catalog's places, motions, magnitudes, spectral types and well-measured distances, and keep the built-in values where it has none. A new choice holds from the next start of a show.
