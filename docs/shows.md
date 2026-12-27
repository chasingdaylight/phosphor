# Shows

Phosphor carries out every command of the show language. This page says what it does with them, where it differs from the Digistar, and what it had to guess.

## Text and compiled files

Shows, models and animations are often there twice, as a text and compiled. Phosphor reads both and compares them, in memory only: it never writes to the user files. The text counts, also where the two differ, since it is damaged far less often and is the author's last word. From the compiled file come the commands of an include file that is missing, a line or number with a damaged byte, the end of a text that was cut off, and the whole if there is no text, or it cannot be read. A text that was edited here, or is more than 10 minutes newer than its compiled file, is left as it is. What was done is told once per file, such as `winter: 3 commands missing or damaged in the text are taken from winter.sf`; nothing is said where the two agree. `play NAME.sf` plays the compiled show alone.

## Commands

- Objects: `declare` (a `local` one is known only to its file, and goes when the file has ended), `adjust` (`brightness`, `definition picture`, `characters`, `ibid` and `null`, `blink`, `scale`, `parameter`, `frame`, `animate`, `focus`, `sharp`, `draw`, `membership`; `depth` is taken, but has no effect), `make` (likewise), `draw`, `erase`, `reset`, `save`, `initialize`, `body` (`rendering`, `trail`). The standard library's objects (`stars`, `milkyway`, `phased`, ...) exist without a declaration, though the Digistar wanted one.
- Motion: `goto` (`cartesian`, `spherical`, `object`, also with a star, `relative`, `stop`, rates), `attitude` (`inertial`, `celestial`, `terrestrial`, `relative`, `stop`, rates), `face` (also with a `/roll rate`), `backaway`, `tour`, `set zenith`.
- Units: a distance without one is in light years; `km`, `au`, `ly` and `miles` may be shortened, so that `m` is a mile. A year of `date rate` and `date step` has 365.2425 days. Brightness, `animate` and `frame` are whole numbers. An angle that is no rate is kept within half a turn, so that a relative turn by -219 degrees goes 141 the other way.
- Dates: `date` (a number or a conventional date), `date now`, `date today [HH:MM]` in the site's time zone, `date step`, `date rate`, `diurnal`.
- Time and files: `play`, `include`, `main`, `pause`, `continue`, `stop`, `end`, `synchronize`; `advance` and `set showtime` run the show fast up to a time, as fast as `set update` and `set advance` allow.
- Settings: `set brightness` (also of `trails`), `set directory`, `set blink`, `projector beam` and `projector lenscover`. Phosphor begins with the beam on and the cover open; `reset` moves neither.
- Told: `show message` and all the reports of `show`; with `/dome` they are written on the dome, until `clear /dome`.
- `buttons` in all forms; `body NAME orrery` shows a body's orbit.
- Taken and kept, but without a device to act on: `output`, `psun`, `pmoon`, `set target`. `psun` and `pmoon` tell their settings.
- `/digistar/bin/reset`, a show file of the Digistar's own that others play, is built in.
- `galactic` and `precess` objects turn with the sky, but come no nearer when the observer travels. `precess` ones are drawn on the equator and equinox of the show's date, and `attitude terrestrial` stands on the Earth of that date.

## The picture

- The beam: the spot is a Gaussian core with a wide faint penumbra, and a line is the spot swept at constant speed, whose pieces add up without seams. The sharp core's sigma is 0.018 % of the picture's width. Light goes as the brightness asked for to the power 2.2, which is what keeps faint stars faint. Defocus widens both parts and moves energy into the penumbra, so a defocused object is softer and dimmer. How wide it gets depends neither on the thickness set for the beam nor on the size of the picture. `adjust ... draw` 2 to 4 gives that many times the light. The phosphor saturates: light = 1 - exp(-energy), in green or white.
- Each point of a line has its own brightness, and the line fades evenly from one point to the next, as the Digistar's beam could. So a line between two dark points is dark.
- The dome master is an ideal equidistant fisheye; lines are cut into short pieces where it bends them.
- Models are kept right-handed, in light-years, with +z the north celestial pole.
- The lens cover (`projector lenscover open` and `close`) takes 5 seconds to turn open or shut, also while the show is paused or runs fast. The window shows it as gray glass over the dome master and as a shadow in the audience's view; in the full screen and in written frames the dome master itself goes dark.
- No projector lens correction: the output assumes an ideal 180-degree fisheye, and a theater's own system slices and warps it.
- Output follows today's fulldome convention, the dome master (IMERSA's fulldome file specifications, read 2026-12-24): a square frame holding a circular equidistant azimuthal fisheye of the hemisphere, zenith at the center, the front of the dome at the bottom of the frame, rear at the top; numbered lossless frames (PNG); 4096 x 4096 usual, 8192 x 8192 for 8K theaters; 30 frames a second recommended, 60 also common; audio separate.

## Guesses

The archive does not settle these; each is marked in the code.

### Objects and motion

- `/until` is linear, and each angle of an attitude or of the zenith goes the short way.
- An attitude is Rz(ra) Ry(-dec) Rx(hdg).
- Obstinate objects stand in dome space untouched by the observer.
- The star field starts at full brightness, and is not seen until a show draws it.
- `focus` 0, 1, 2 and 3 are 100, 82, 58 and 0 percent of the most defocus.
- A `reset` keeps shapes and memberships.
- A member follows its parent's brightness, `focus`, `draw` and `sharp` until it is given one of its own.
- `face` turns the shortest way.
- The button box starts lit.
- A body of the solar system is a dot until a show gives it another shape.
- The dials begin turned on, with the inertial attitude and its rate.
- `dials 1 scale` is how far a turn goes, in degrees, light years, days or percent.
- `dials 1 adjust vectors` is about the size of a vector model along its axes.
- An observer or object that goes to a body moves along with it.
- A body rendered as `dot` has its orbit for a space, as on the Digistar: a circle of a meter around the origin, such as the library's `orrery`, is the ellipse on which it goes around its parent, and a dot at a meter on +x is the body itself.
- A trail is drawn where the observer saw the body pass, at half its brightness unless `set brightness trails` says otherwise.

### Time and files

- A file's local objects stay until the last change it began is complete.
- `advance` takes a span of time, not a time of day of the show.
- A `tour` goes through its places in a curve without corners, at each in its time. The curve is drawn by the distances between the places, sets off the way the object was already going, and comes to rest at the last place; a tour of one place is a straight line with a soft start and stop. The kind of curve is a guess, chosen because it keeps the rider of a roller coaster in one show above its rails.
- A picture is due every 40 ms and passes over at most 1 s of the show, unless `set update` and `set advance` say otherwise.
- A `pause` with a time ends by itself.
- Time code begins with the first `synchronize` and runs along with the show, so that `/wait` waits only for later codes.
- `save` keeps an object from one `reset`, and of the observer the place, the attitude and the date.

### Light and text

- The light of a depth-cued model falls with the distance in meters, or its square, from the strength in its file, and is never more than full.
- Where text on the dome stands, and how large it is, are guesses too.
- An orbit is a line at half brightness.

## Not yet

Time code from a device or a soundtrack, the window and the GPU on other systems than Windows (where, unless the site's time zone is set, local time is taken for Universal Time), and live output to a second display. `show dm star` has no number to tell. The beam's energies and widths are guesses set by eye, not measured against the real display.
