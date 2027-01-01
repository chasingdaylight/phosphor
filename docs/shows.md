# Shows

Phosphor runs every command of the show language. This page describes what it does with them, where it differs from the Digistar, and what is a guess. The [language reference](../src/data/reference.md) has the syntax of each command.

## Text and compiled files

Shows, models, and animations often exist both as text and compiled. Phosphor compares the two in memory and never writes to the user files.

The text wins where they differ: it is damaged far less often, and it is the last word of the author. The compiled file supplies:

- the commands of a missing include file;
- a line or number with a damaged byte;
- the end of a text that was cut off;
- everything, if the text is missing or cannot be read.

A text is left as it is if you edited it here, or if it is more than 10 minutes newer than its compiled file. Repairs are reported once per file, such as `winter: 3 commands missing or damaged in the text are taken from winter.sf`. `play NAME.sf` plays only the compiled show.

## Commands

- **Objects:** `declare`, `adjust` (`brightness`, `definition picture`, `characters`, `ibid`, and `null`, `blink`, `scale`, `parameter`, `frame`, `animate`, `focus`, `sharp`, `draw`, `membership`), `make` (likewise), `draw`, `erase`, `reset`, `save`, `initialize`, `body` (`rendering`, `trail`). `adjust ... depth` is accepted but has no effect. A `local` object exists only for its file and goes when the file ends. Unlike on the Digistar, the standard objects (`stars`, `milkyway`, `phased`, ...) need no declaration.
- **Motion:** `goto` (`cartesian`, `spherical`, `object`, also with a star, `relative`, `stop`, rates), `attitude` (`inertial`, `celestial`, `terrestrial`, `relative`, `stop`, rates), `face` (also with a `/roll rate`), `backaway`, `tour`, `set zenith`.
- **Units:** distances without a unit are in light years; `km`, `au`, `ly`, and `miles` can be shortened, so `m` is a mile. A year of `date rate` and `date step` has 365.2425 days. Brightness, `animate`, and `frame` are whole numbers. An angle that is not a rate is kept within half a turn, so a relative turn by -219 degrees goes 141 the other way.
- **Dates:** `date` (a number or a conventional date), `date now`, `date today [HH:MM]` in the site time zone, `date step`, `date rate`, `diurnal`.
- **Time and files:** `play`, `include`, `main`, `pause`, `continue`, `stop`, `end`, `synchronize`. `advance` and `set showtime` run the show fast up to a time, as fast as `set update` and `set advance` allow.
- **Settings:** `set brightness` (also of `trails`), `set directory`, `set blink`, `projector beam`, and `projector lenscover`. Phosphor starts with the beam on and the cover open; `reset` changes neither.
- **Messages:** `show message` and all reports of `show`. With `/dome` they are written on the dome until `clear /dome`.
- **Buttons and orbits:** `buttons` in all forms; `body NAME orrery` shows the orbit of a body.
- **[Only in Phosphor](#only-in-phosphor):** `lights`, `audio`, and the models of the constellation boundaries.
- **Accepted, but without a device:** `output`, `psun`, `pmoon`, `set target`. `psun` and `pmoon` report their settings.
- **Built in:** `/digistar/bin/reset`, a show file of the Digistar that others play.

`galactic` and `precess` objects turn with the sky, but do not come nearer when the observer travels. `precess` objects are drawn on the equator and equinox of the show date, and `attitude terrestrial` stands on the Earth of that date.

### Only in Phosphor

A Digistar does not have these, so a show that must also run on one cannot use them.

These models are the official constellation boundaries of the International Astronomical Union (IAU):

| Model | Shows |
| --- | --- |
| `ad:bound88` | The boundaries of all 88 constellations |
| `ad:boundori`, and so on | Those of one constellation: `bound` and its IAU abbreviation |

These commands control the lights of the theater view. `phosphor check` points out where a show uses them or `audio`.

| Command | Effect |
| --- | --- |
| `lights house on` or `off` | The house lights |
| `lights cove on` or `off` | Fades the cove lights up or down, in up to 10 seconds |
| `lights strobe` | One flash |
| `lights` | Reports the house and cove lights |

They never change the dome master, and work as on [their buttons](window.md#the-button-box).

Phosphor has no sound yet. These commands are accepted, so that shows can be written for it, but they do nothing except say so:

| Command | Planned effect |
| --- | --- |
| `audio play FILE` | Plays a file from its start; a name with blanks needs quotes |
| `audio play` | Goes on after a pause |
| `audio pause` | Holds the position |
| `audio stop` | Stops, and goes back to the start |
| `audio goto 1:30` | Goes to a time in the file |
| `audio goto code 1:00:00` | Goes to a time code |
| `audio volume 80` | Sets the volume in percent |
| `audio source auto`, `file`, or `input` | Chooses where `synchronize` gets its time code |
| `audio` | Reports the file, the position, and the time code |

These work only when typed in [the command window](window.md#the-command-window), not in a show file:

| Command | Effect |
| --- | --- |
| `fade` | Fades the dome out in a second, then stops all shows and resets everything |
| `cd`, `pwd`, `ls`, `edit` | Go through the folders and open files |
| `exit`, `quit` | Close the window |
| `man NAME`, `help NAME` | Explain a command or a topic from the [language reference](../src/data/reference.md); the name may be shortened as commands are. Alone, they list all commands |

## The picture

- **Beam:** a spot is a Gaussian core with a wide, faint penumbra, and a line is that spot swept at constant speed, without seams. The sigma of the sharp core is 0.018 % of the picture width.
- **Brightness:** light is the requested brightness to the power 2.2, which keeps faint stars faint. `adjust ... draw` 2 to 4 gives that many times the light. The phosphor saturates: light = 1 - exp(-energy), in green or white.
- **Defocus:** both parts of the beam widen and energy moves into the penumbra, so an object gets softer and dimmer. Lines also lose light as they widen: at full defocus, about three quarters of it. The width depends neither on the beam thickness setting nor on the picture size.
- **Lines:** brightness fades evenly from one point to the next, as with the beam of the Digistar, so a line between two dark points is dark.
- **Projection:** the dome master is an ideal equidistant fisheye; lines are cut into short pieces where it bends them.
- **Models:** right-handed, in light years, with +z at the north celestial pole.
- **Lens cover:** `projector lenscover open` and `close` take 9.5 seconds, also while the show is paused or runs fast. The lids lie low beside the lens when open, so on closing they reach the light only after about 3 seconds, and on opening they are out of it about 3 seconds before they stop. The window shows the cover as gray glass over the dome master and as a shadow in the theater view. In full screen and in written frames, the dome master itself goes dark.
- **Projector lens:** not corrected. The output is an ideal 180-degree fisheye; the theater system slices and warps it.
- **Output:** the usual fulldome format (IMERSA fulldome file specifications, read 2026-12-24). A square PNG frame holds the hemisphere as a circular, equidistant azimuthal fisheye, with the zenith at the center, the front at the bottom, and the rear at the top. Usual sizes are 4096 x 4096, and 8192 x 8192 for 8K theaters. The recommended rate is 30 frames a second; 60 is also common. Audio is separate.

## Guesses

Neither the vendor guides nor old show files settle these. Each is marked in the code.

### Objects and motion

- Each angle of an attitude or the zenith goes the short way with `/until`.
- An attitude given later ends an attitude rate, and a place given later ends a `goto` rate; one given at the same time as the rate does not. A guess from shows that spin or move the observer or an object and then give an attitude or a place with no stop between.
- An attitude is Rz(ra) Ry(-dec) Rx(hdg).
- Obstinate objects stay fixed in dome space, whatever the observer does.
- The star field starts at full brightness, but is not seen until a show draws it.
- `focus` 0, 1, 2, and 3 are 100, 67, 33, and 0 percent of full defocus.
- A `reset` keeps shapes and memberships.
- A member follows the brightness, `focus`, `draw`, and `sharp` of its parent until it gets its own.
- `face` turns the shortest way.
- The button box starts lit.
- A body of the solar system is a dot until a show gives it another shape.
- The dials start on, with the inertial attitude and its rate.
- `dials 1 scale` is how far a turn goes, in degrees, light years, days, or percent.
- `dials 1 adjust vectors` is about the size of a vector model along its axes.
- An observer or object that goes to a body moves along with it.
- A body rendered as `dot` uses its orbit as its space, as on the Digistar. A circle with a radius of one meter around the origin, such as `orrery` in the library, becomes the orbit around the parent, and a dot at one meter on +x is the body itself.
- A trail is drawn where the observer saw the body pass, at half its brightness unless `set brightness trails` says otherwise. It gets a point when the body has gone 0.02 radians as the observer sees it, or after half a second, so its end can be a little behind the body.

### Time and files

- Commands of different files that are due at the same time run file by file, starting with the file that began first.
- The local objects of a file stay until the last change it started is complete.
- `advance` takes a span of time, not a time on the show clock.
- A `tour` passes its places on a smooth curve, a cubic spline, each at its time. The curve is shaped by the distances between places, and starts in the direction the object was already moving. The speed changes smoothly too, and the object does not slow down for the last place: it arrives at speed and stops there. A tour of one place is a straight line with a soft start. Which curve a Digistar II used is not known; this one is a guess. Beside a long straight piece, the curve bulges, so a ride can leave a tunnel that an old show meant it to stay in.
- While a show runs fast, a picture covers at most 1 s of it, unless `set advance` says otherwise. A picture is due every 20 ms, the nominal time of a Digistar II, unless `set update` says otherwise.
- A `pause` with a time ends by itself.
- Time code starts with the first `synchronize` and runs with the show, so `/wait` waits only for later codes.
- `save` keeps an object through one `reset`; for the observer it keeps the place, attitude, and date.

### Light and text

- The brightness of a depth-cued model falls with the logarithm of its light, as star magnitudes do; the light is the strength in its file divided by the distance in meters, or by its square.
- The place, size, and typeface of text on the dome. The typeface is Hershey Roman Complex, as on the grids of a Digistar.
- An orbit is a line at half brightness.

## Not yet

- Sound, and time code from a device or a soundtrack.
- The window and the GPU on systems other than Windows. There, local time is taken as Universal Time unless the site time zone is set.
- Live output to a second display.
- A number for `show dm star`.
- Beam energies and widths measured against a real display; they are set by eye.
