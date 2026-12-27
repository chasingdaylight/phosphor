# The settings

File, Settings has the site's settings. They are kept in a file of the kind the Digistar kept its own in, `site_info`: lines of `setenv NAME value`, next to the program. The window writes the file at its first start, with the values of the Boonshoft Museum of Discovery in Dayton, Ohio. Lines that Phosphor does not know stay as they are.

The time zone is one of the [IANA Time Zone Database](https://www.iana.org/time-zones), which Phosphor has: choose it from the list or type its name, such as `US/Central` or `America/Chicago`. Summer time then comes and goes as it did in the year that the show is in, and by the present rules in the years to come. If it is empty, Phosphor goes by the clock of your computer. In the file it is `PHOSPHOR_TIME_ZONE`.

Governments change their clocks, so the window asks the database's publisher in the background, when it starts and once a day at most, and at each midnight once it has run for a day, for a newer release, and keeps it as `phosphor/tzdata.zi` in the user's local application data. If that cannot be had, a message says so, and the last one that was downloaded is used, or else the one that is built in. The other commands, such as `phosphor play`, use what the window has downloaded, and do not go to the network.

| Variable | Option | Meaning |
| --- | --- | --- |
| `PHOSPHOR_DSUSER` | `--dsuser DIR` | The copy of the user files, which shows call `/dsuser`; `../dsuser` if nothing says otherwise |
| `PHOSPHOR_AD` | `--ad DIR` | The standard object library, which shows call `ad:`. Usually empty: Phosphor has objects of its own for it. With a folder, what is in it comes first, and the built-in objects stand in for the rest; a path that begins with `/dsuser` is in the user files. Built in are dots, disks, grids, star fields, galaxies, constellations and their borders (`ad:bound88`, `ad:boundori`), globes and sky surveys |
| `DS_SITE` | | The site's name, for the window's title, after the program's version; Boonshoft Museum of Discovery in a new file |
| `DS_SITE_LATITUDE`, `DS_SITE_LONGITUDE` | `--site LAT LON` | Where `attitude terrestrial here` is, as `dd:mm:ss` or degrees; south and west are negative; `39:46` and `-84:12` if nothing says otherwise |
| `PHOSPHOR_DEFOCUS_CORE` | | An object as far out of focus as it goes: the width of its beam, in widths of the sharp beam at a thickness of 100 percent; `30` if nothing says otherwise |
| `PHOSPHOR_DEFOCUS_PENUMBRA` | | The width of the glow around the beam, in widths of the beam; `2.5` if nothing says otherwise |
| `PHOSPHOR_DEFOCUS_SHARE` | | The part of the light in the glow, in percent, as far out of focus as it goes; `75` if nothing says otherwise |
| `PHOSPHOR_SCROLLBACK` | | How many lines the messages and the command window scroll back, from `100` to `1000000`; `10000` if nothing says otherwise |
| `PHOSPHOR_THEATER_DIAMETER`, `PHOSPHOR_THEATER_TILT`, `PHOSPHOR_THEATER_RIM` | `--theater DIAMETER TILT RIM` | The dome of the audience's view: its diameter in meters, from `5` to `40`; how far it leans to the front, in degrees, up to `30`; and the height of its rim in meters, from `0.5` to 0.3 of the diameter. `15`, `0` and `2.4` if nothing says otherwise |
| `PHOSPHOR_THEATER_FIELD` | | How many degrees of sky the dome shows, from `120` to `180`; `180` if nothing says otherwise |
| `PHOSPHOR_THEATER_LIGHT` | | The light of the picture in the audience's view, in percent, from `10` to `400`; `100` if nothing says otherwise |
| `PHOSPHOR_THEATER_SEATS` | `--seats PLAN` | `rows`, `rings` or `none`; `rows` if nothing says otherwise |
| `PHOSPHOR_BEAM_WIDTH` | `--beam PERCENT` | The width of the projector's beam, in percent, from `20` to `500`; `100` if nothing says otherwise |
| `PHOSPHOR_BEAM_BRIGHTNESS` | `--exposure E` | Its brightness, in percent, from `10` to `400`; the option takes 1 for 100 percent. `75` if nothing says otherwise |
| `PHOSPHOR_STARS` | | The star catalog: `sao` (built in, the usual one), `hyg`, `gaia`, `hipparcos` or `yale`; see [the stars](sky.md#the-stars) |
| `PHOSPHOR_STARS_HYG`, `PHOSPHOR_STARS_GAIA`, `PHOSPHOR_STARS_HIPPARCOS`, `PHOSPHOR_STARS_YALE` | | The file of each catalog |
| `PHOSPHOR_STARS_HYG_MIRRORS`, and so on | | Where that catalog is downloaded, in place of the built-in list: addresses with blanks between them, tried in that order; only in the file |
| any other name | | An alias: `setenv obj /dsuser/shows/objects` makes `obj:` a name for that folder |

The option counts before the environment variable, and that before the file. Aliases and mirrors are read from the file only.
