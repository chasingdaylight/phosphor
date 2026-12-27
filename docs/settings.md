# The settings

File, Settings has the site settings. They are saved next to the program in `site_info`, in the format of the Digistar: lines of `setenv NAME value`. The first start creates the file, with the values of the Boonshoft Museum of Discovery in Dayton, Ohio. Lines that Phosphor does not know stay as they are.

An option overrides the environment variable, which overrides the file. Aliases and mirrors are read from the file only.

| Variable | Option | Default | Meaning |
| --- | --- | --- | --- |
| `PHOSPHOR_DSUSER` | `--dsuser DIR` | `../dsuser` | The copy of the user files, `/dsuser` in shows |
| `PHOSPHOR_AD` | `--ad DIR` | | The folder of the standard objects, `ad:` in shows; see [below](#the-standard-objects) |
| `DS_SITE` | | Boonshoft Museum of Discovery | The site name, for the window title |
| `DS_SITE_LATITUDE`, `DS_SITE_LONGITUDE` | `--site LAT LON` | `39:46`, `-84:12` | The place of `attitude terrestrial here`, as `dd:mm:ss` or degrees; south and west are negative |
| `PHOSPHOR_TIME_ZONE` | | `system` | The time zone; see [below](#the-time-zone) |
| `PHOSPHOR_DEFOCUS_CORE` | | `30` | Beam width at full defocus, in widths of the sharp beam at 100 percent |
| `PHOSPHOR_DEFOCUS_PENUMBRA` | | `2.5` | Width of the glow around the beam, in beam widths |
| `PHOSPHOR_DEFOCUS_SHARE` | | `75` | Percent of the light in the glow at full defocus |
| `PHOSPHOR_TEXT_FONT` | | `hershey` | Typeface of text in shows: `hershey`, as on the grids of a Digistar, or `plain`, with single strokes and no small letters |
| `PHOSPHOR_SCROLLBACK` | | `10000` | Lines that the messages and the command window keep, `100` to `1000000` |
| `PHOSPHOR_THEATER_DIAMETER` | `--theater DIAMETER TILT RIM` | `15` | Dome diameter in the audience view, `5` to `40` meters |
| `PHOSPHOR_THEATER_TILT` | second value of `--theater` | `0` | Tilt of the dome to the front, up to `30` degrees |
| `PHOSPHOR_THEATER_RIM` | third value of `--theater` | `2.4` | Height of the rim in meters, from `0.5` to 0.3 of the diameter |
| `PHOSPHOR_THEATER_FIELD` | | `180` | Degrees of sky on the dome, `120` to `180` |
| `PHOSPHOR_THEATER_LIGHT` | | `100` | Light of the picture in the audience view, `10` to `400` percent |
| `PHOSPHOR_THEATER_SEATS` | `--seats PLAN` | `rows` | `rows`, `rings`, or `none` |
| `PHOSPHOR_BEAM_WIDTH` | `--beam PERCENT` | `100` | Beam width, `20` to `500` percent |
| `PHOSPHOR_BEAM_BRIGHTNESS` | `--exposure E` | `75` | Beam brightness, `10` to `400` percent; the option takes 1 for 100 percent |
| `PHOSPHOR_STARS` | | `sao` | The star catalog: `sao` (built in), `hyg`, `gaia`, `hipparcos`, or `yale`; see [the stars](sky.md#the-stars) |
| `PHOSPHOR_STARS_HYG`, `PHOSPHOR_STARS_GAIA`, `PHOSPHOR_STARS_HIPPARCOS`, `PHOSPHOR_STARS_YALE` | | | The file of each catalog |
| `PHOSPHOR_STARS_HYG_MIRRORS`, and so on | | | Download addresses of that catalog, separated by blanks and tried in order, in place of the built-in ones |
| any other name | | | An alias: `setenv obj /dsuser/shows/objects` makes `obj:` a name for that folder |

## The standard objects

`PHOSPHOR_AD` is usually empty, because Phosphor has its own: dots, disks, grids, star fields, galaxies, constellations and their borders (`ad:bound88`, `ad:boundori`), globes, and sky surveys. If you set a folder, its files come first and the built-in objects fill in the rest. A path that begins with `/dsuser` is in the user files.

## The time zone

`Follow system` (`system` or nothing in the file) uses the time zone of the computer. You can also choose or type any zone of the [IANA Time Zone Database](https://www.iana.org/time-zones), such as `US/Central` or `America/Chicago`. Daylight saving time follows the rules of the year that the show is in, and the present rules for future years.

The window looks for a newer database in the background, when it starts and at midnight, at most once a day. It is kept as `%LOCALAPPDATA%\phosphor\tzdata.zi`. If the download fails, a message says so, and Phosphor uses the last download or the built-in database. Other commands, such as `phosphor play`, use the downloaded database but never the network.
