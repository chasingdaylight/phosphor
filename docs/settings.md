# The settings

File, Settings has the site settings. They are saved next to the program in `site_info`, in the format of the Digistar: lines of `setenv NAME value`. The first start creates the file, with the values of the Boonshoft Museum of Discovery in Dayton, Ohio. Lines that Phosphor does not know stay as they are.

![The settings](images/settings-dialog.png)

The theater and the beam have [a window of their own](window.md#the-theater-and-the-beam).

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
| `PHOSPHOR_SCROLLBACK` | | `10000` | Lines that the messages and the command window keep, `100` to `1000000` |
| `PHOSPHOR_THEATER_DIAMETER` | `--theater DIAMETER TILT RIM` | `15.24` | Dome diameter in the theater view, `5` to `40` meters |
| `PHOSPHOR_THEATER_TILT` | second value of `--theater` | `0` | Tilt of the dome to the front, up to `30` degrees |
| `PHOSPHOR_THEATER_RIM` | third value of `--theater` | `2.6` | Height of the rim in meters, from `0.5` to 0.3 of the diameter |
| `PHOSPHOR_THEATER_FIELD` | | `180` | Degrees of sky on the dome, `120` to `180` |
| `PHOSPHOR_THEATER_LIGHT` | | `100` | Light of the picture in the theater view, `10` to `400` percent |
| `PHOSPHOR_THEATER_DARK` | | `40` | Light of the room with the house lights off, from `0` (pitch black) to `100` (fully lit). It works like a fader for sound, with fine steps near the dark: the usual `40` is 2.6 percent of the full light |
| `PHOSPHOR_THEATER_BRIGHT` | | `100` | The same with the house lights on |
| `PHOSPHOR_THEATER_SEAT_REFLECTIVITY` | | `100` | How much light the seats throw back, `0` to `400` percent |
| `PHOSPHOR_COVE_RED`, `PHOSPHOR_COVE_GREEN`, `PHOSPHOR_COVE_BLUE` | | `135`, `206`, `235` | Color of the cove lights, each part `0` to `255`; sky blue |
| `PHOSPHOR_STROBE_TAPER` | | `0.35` | Seconds in which the flash of the strobe fades to dark, `0` to `10` |
| `PHOSPHOR_THEATER_SEATS` | `--seats PLAN` | `rows` | `rows`, `rings`, or `none` |
| `PHOSPHOR_RENDER_FPS` | | `50` | Pictures per second of a show, `10` to `120`, until it sets its own with `set update`. The usual `50` is the nominal rate of a Digistar II |
| `PHOSPHOR_SYNC_FPS` | | `render` | Frames per second to expect from [the time code that a show follows](window.md#the-dome-master): `render` for the same as the pictures, or `23.976`, `24`, `25`, `29.97`, `30`, `50`, `59.94`, `60`, or `120` |
| `PHOSPHOR_SYNC_DROPFRAME` | | `true` | Whether that code is drop-frame at `29.97` and `59.94`: `true` or `false`. Without drop-frame, the code falls behind the clock by 3.6 seconds an hour, as it always does at `23.976` |
| `PHOSPHOR_BEAM_WIDTH` | `--beam PERCENT` | `100` | Beam width, `20` to `500` percent |
| `PHOSPHOR_BEAM_BRIGHTNESS` | `--exposure E` | `60` | Beam brightness, `10` to `400` percent; the option takes 1 for 100 percent |
| `PHOSPHOR_BEAM_SATURATION` | `--white` for `0` | `50` | Color of the beam, from `0` (white) to `100` percent (the greenest) |
| `PHOSPHOR_STARS` | | `sao` | The star catalog: `sao` (built in), `hyg`, `gaia`, `hipparcos`, or `yale`; see [the stars](sky.md#the-stars) |
| `PHOSPHOR_STARS_HYG`, `PHOSPHOR_STARS_GAIA`, `PHOSPHOR_STARS_HIPPARCOS`, `PHOSPHOR_STARS_YALE` | | | The file of each catalog |
| `PHOSPHOR_DIALBOX_PORT` | | | The serial port of [the dial box](dial-box.md#using-it-with-phosphor), such as `COM3`; empty for none |
| `PHOSPHOR_STARS_HYG_MIRRORS`, and so on | | | Download addresses of that catalog, separated by blanks and tried in order, in place of the built-in ones |
| any other name | | | An alias: `setenv obj /dsuser/shows/objects` makes `obj:` a name for that folder |

## The standard objects

`PHOSPHOR_AD` is usually empty, because Phosphor has its own: dots, disks, grids, star fields, galaxies, constellations and [their boundaries](shows.md#only-in-phosphor), globes, and sky surveys. If you set a folder, its files come first and the built-in objects fill in the rest. A path that begins with `/dsuser` is in the user files.

## The time zone

`Follow system` (`system` or nothing in the file) uses the time zone of the computer. You can also choose or type any zone of the [IANA Time Zone Database](https://www.iana.org/time-zones), such as `US/Central` or `America/Chicago`. Daylight saving time follows the rules of the year that the show is in, and the present rules for future years.

The window looks for a newer database in the background, when it starts and at midnight, at most once a day. It is kept as `%LOCALAPPDATA%\phosphor\tzdata.zi`. If the download fails, a message says so, and Phosphor uses the last download or the built-in database. Other commands, such as `phosphor play`, use the downloaded database but never the network.
