# Phosphor language reference

This text was written for Phosphor and describes the show language as Phosphor reads it. The command window prints a section with `man NAME`, and Help, Language reference shows all of it. Words in capitals stand for what you write, square brackets enclose what may be left out, and a bar separates choices.

## Lines

How a line of a show is built.

A line has an optional time, a command, and its qualifiers:

```text
0:10  draw stellar ship
+5    adjust ship brightness 40 /until +3   ; dims in three seconds
      end
```

- Blanks, tabs, and commas separate the words. A comma means no more than a blank.
- Capital and small letters are the same in keywords and in the names of objects.
- A semicolon begins a comment, which runs to the end of the line. Inside quotes, it is an ordinary character.
- Text between single quotes, as `'two words'`, is one word and keeps its blanks.
- Empty lines are skipped, and nothing is read after `end`.
- A line without a time runs at the time of the line before it.
- In the command window, a command is typed without a time and runs at once.

See also: `man times`, `man qualifiers`, `man abbreviations`.

## Times

How times and time spans are written.

A time is `[[H:]M:]S[.F]`: seconds, optionally with minutes and hours before them, and with a decimal fraction of the seconds.

```text
90
1:30
0:01:30.5
```

- In front of a line, a time is the show time at which the line runs, counted from the start of its file.
- With a `+` in front, it is counted from the time of the line before: `+5` is five seconds later.
- A file played with `/clock 2` runs through its times twice as fast.
- After `/until`, a time with `+` is counted from the time of its own line, and a time without it is a show time of the file.
- Commands that take a time span (`pause`, `advance`, `set advance`, `output`) or a time code (`synchronize`, `audio goto`) read it in the same form.

## Numbers

How numbers are written.

- A number is decimal, with an optional sign, fraction, and exponent: `12`, `-0.5`, `1.5e3`.
- Where a whole number is wanted (brightness, `frame`, `animate`), the fraction is dropped.
- Brightness is a percentage: 0 is dark and 100 is full.
- Button numbers, levels, blink groups, and similar counts are whole numbers from 0 to 255.

## Angles

How angles are written, and what an attitude is.

- An angle is in degrees, except a right ascension, which is in hours.
- It may have minutes and seconds after colons, and a sign in front: `6.75`, `6:45`, `-16:42:58`. Each part may have a decimal fraction.
- An angle that is not a rate is kept between -180 and 180 degrees, so a gradual turn goes the short way. A turn by -219 degrees goes 141 degrees the other way.
- A rate is in degrees a second, or hours a second for a right ascension, and is not limited.
- An attitude is three angles: the right ascension and declination that the forward axis points at, and the heading, a turn about that axis.
- The axes of an object are forward, left, and up. The forward axis of the observer is the zenith of the dome.
- Yaw, pitch, and roll are turns of an object about its own axes.

## Distances

How distances and places are written.

- A distance is in light years unless a unit follows: `ly`, `km`, `au`, or `miles`. The unit may stand against the number or be the next word: `3au`, `3 au`.
- A unit may be shortened to `l`, `k`, `a`, or `m`. So `m` is a mile, not a meter.
- A place in `cartesian` form is X, Y, and Z, with +Z toward the north celestial pole and +X toward right ascension 0 on the equator.
- A place in `spherical` form is a right ascension in hours, a declination in degrees, and a distance.
- The origin is the Sun.

## Objects

What objects are and how they are named.

An object is a name with a picture: a model, an animation, or text. Commands place it, turn it, size it, set its brightness, and draw it. The usual order is:

```text
declare local ship
adjust ship definition picture models/ship
goto cartesian 0 0 5 /object ship
draw stellar ship
```

- The observer is the viewpoint of the dome. `goto`, `attitude`, `face`, and the `show` reports act on the observer unless `/object NAME` names an object.
- A `local` object belongs to the file that declares it and goes when that file ends. A `global` object is known to all files and stays when its file ends.
- An object can have members, which move, turn, and change size with it. A member also takes its brightness, `focus`, `draw`, and `sharp` from the object until it gets its own.
- The standard objects need no declaration: the models of the object library, such as `stars` and `milkyway`, and the bodies of the solar system, such as `sun`, `moon`, `earth`, `mars`, and `halley`. A Digistar II needs the declaration, so a show that must also run there has it.
- `ls ad:` lists the object library.

## Stars

How a star is named in `goto object`, `face object`, and `show ... star`.

```text
goto object vega
goto object cor caroli
face object bs 4295
show distance star tau cet
show vmag star 61 cyg
```

- By its name, in one or two words.
- By a catalog number: `bs` or `hr`, `hd`, `sao`, or `gc`, with the number as the next word or against the letters (`bs4295`).
- By a Greek letter written out, with at least its first two letters, and a constellation: `tau cet`, `epsilon eridani`. If several stars share the letter, the brightest is meant.
- By a Flamsteed number and a constellation: `61 cyg`.
- In `goto object` and `face object`, a star comes before an object of the same name.

## Files

How shows, models, and folders are named.

- A show is `.sfa` as text and `.sf` compiled.
- A model is `.vla` as text and `.vl` compiled.
- An animation is `.afa` as text and `.af` compiled.
- An include file is `.inc`, and is text only.
- A name is usually written without its extension. Where both files exist, the text counts, and the compiled file fills in what the text lacks. `play NAME.sf` plays the compiled show alone.
- A name that does not begin with `/` or an alias is looked for in the folder of `set directory`, or of `cd` in the command window, and then beside the file that names it.
- `/dsuser/` is the top of the user files.
- `ad:NAME` is a model of the standard object library.
- The settings can give a folder an alias: with the alias `obj`, the name `obj:ship` is the file `ship` in that folder.
- A file name runs to the next blank, and a `/` inside it never begins a qualifier. Leave a blank before a qualifier: `play park/ride /clock 2`.

## Qualifiers

The options that begin with a slash.

A qualifier follows the command words. Some take a value, which is the next word. If a qualifier is written twice, the last one counts.

- `/until TIME`: the change is gradual and is complete at TIME. `+3` is three seconds after the time of the line. It works with `adjust` (brightness, `scale`, `frame`, `animate`, `parameter`), `goto`, `attitude`, `face`, `backaway`, `date`, `diurnal`, `set brightness`, and `set zenith`. In the command window, write the time with `+`.
- `/object NAME`: the command acts on that object, not on the observer. It works with `goto`, `attitude`, `face`, `dials`, and the reports of `show`.
- `/relative`: the value is added to the present one. It works with `adjust` (brightness, `frame`, `animate`, `parameter`), `attitude`, `date rate`, and `diurnal`.
- `/clock NUMBER`: with `play`, the speed of the file, where 1 is normal; with `date step`, the seconds from one step to the next.
- `/roll [rate] ANGLE`: with `face`, the heading to keep, or how fast it turns in degrees a second.
- `/dome SLOT`: with `show`, writes the text on the dome; with `clear`, removes it. The slots are 1 to 4, from the top line down.
- `/pause` and `/wait`: with `advance` and `set showtime`, the show holds at the time it has run to. With `synchronize`, `/wait` waits for the time code.
- `/continuous`: with `output`.
- `/terminal`, `/prompt`, and `/parameter`: each is read with one value and has no effect.

A qualifier may be shortened. Where several begin alike, the first of this list is meant: `until`, `object`, `dome`, `terminal`, `clock`, `prompt`, `parameter`, `wait`, `roll`, `relative`, `pause`, `continuous`. So `/u` is `/until`, `/o` is `/object`, `/c` is `/clock`, `/r` is `/roll`, `/re` is `/relative`, `/p` is `/prompt`, `/pau` is `/pause`, and `/co` is `/continuous`.

## Abbreviations

How keywords may be shortened.

```text
adj ship br 50 /u +2
att in 6:45 -16:43 0
```

- A keyword may be cut to its first letters, as long as only one keyword that can stand at that place begins with them. `dr` is `draw`, but `d` could also be `date`, `declare`, `dials`, or `diurnal`, and is refused.
- A whole keyword always counts as itself, even if a longer one begins with it.
- A word that goes on after a whole keyword is read as that keyword: `resets` is `reset`.
- The section of each command gives its shortest form. The words after the command are shortened by the same rule.
- A month needs at least three letters.
- Names of objects and files are never shortened.
- Qualifiers and units have their own rules; see `man qualifiers` and `man distances`.

## adjust

Changes one property of an object.

```text
adjust NAME brightness PERCENT
adjust NAME scale scalar FACTOR
adjust NAME scale vector X Y Z
adjust NAME definition picture FILE
adjust NAME definition characters 'TEXT'
adjust NAME definition ibid OTHER
adjust NAME definition null
adjust NAME membership add OTHER
adjust NAME membership remove OTHER
adjust NAME membership none
adjust NAME blink on|off|GROUP
adjust NAME focus LEVEL
adjust NAME sharp on|off
adjust NAME draw COUNT
adjust NAME frame NUMBER
adjust NAME animate RATE
adjust NAME parameter VALUE
adjust NAME depth NUMBER
```

- `brightness`: a whole percentage, from 0 (dark) to 100 (full). A new object has 100.
- `scale scalar`: the size on all axes, where 1 is the size in the file. `scale vector` sets each axis by itself.
- `definition picture`: gives the object a model or an animation from a file. The object keeps its earlier picture until the new one is loaded.
- `definition characters`: makes the quoted text the picture.
- `definition ibid`: the object shares the picture of OTHER.
- `definition null`: takes the picture away.
- `membership add`: OTHER becomes a member of NAME. `remove` ends that, and `none` ends all memberships of NAME.
- `blink`: the object blinks in time with a group that `set blink` defines. `on` is group 1, and `off` ends the blinking.
- `focus`: from 0 (softest) to 3 (sharp).
- `sharp on`: the object is drawn sharp, whatever its `focus` is.
- `draw`: how many times the beam draws the object in a picture. 2 to 4 give that many times the light.
- `frame`: the frame of an animation to show, counted from 0. Past the last frame, the count begins again.
- `animate`: frames a second, as a whole number; 0 holds the frame.
- `parameter`: from 0 to 1. It moves the points of a parametric model from their first places to their second.
- `depth`: read, but without effect.

Qualifiers: `/until TIME` with `brightness`, `scale`, `frame`, `animate`, and `parameter`; `/relative` with `brightness`, `frame`, `animate`, and `parameter`.

```text
adjust ship brightness 0 /until +4
adjust ship scale scalar 2.5
adjust title definition characters 'Welcome'
adjust fleet membership add ship
```

Shortest form: `adj`. Before `scalar` or `vector`, a single `s` is read as `scale`, as the oldest shows write it.

## advance

Runs the show fast for a span of time.

```text
advance TIME [/pause] [/wait]
```

- TIME is how much show time to pass, counted from now, as seconds or `M:S`.
- The show then goes on at normal speed. With `/pause` or `/wait`, it holds there until `continue`.
- How fast it runs depends on `set update` and `set advance`.

```text
advance 2:00 /pause
```

Shortest form: `adv`. See also: `set showtime`.

## attitude

Turns the observer or an object.

```text
attitude inertial [rate] RA DEC HEADING
attitude celestial [rate] RA DEC HEADING
attitude relative [rate] YAW PITCH ROLL
attitude terrestrial LATITUDE LONGITUDE HEADING
attitude terrestrial here
attitude stop
```

- `inertial`: the right ascension in hours and the declination in degrees that the forward axis points at, and the heading in degrees, on the equator of the year 2000.
- `celestial`: the same on the equator and equinox of the show date.
- `relative`: a turn from the present attitude about the own axes, in degrees.
- `rate`: the angles are speeds, a second. A rate goes on until it is set to 0, `attitude stop` ends it, or a later command gives an attitude.
- `terrestrial`: puts the zenith of the observer over a place on the Earth at the show date. Latitude and longitude are in degrees, with north and east positive. `here` is the site of the settings.
- `stop`: ends the rates.

Qualifiers: `/object NAME`; `/until TIME`; `/relative` adds the angles to the present ones.

```text
attitude inertial 5:35 -5:23 0 /until +10
attitude relative rate 2 0 0 /object ship
attitude terrestrial here
```

Shortest form: `at`.

## audio

Plays sound. Only in Phosphor, and without effect so far.

```text
audio play [FILE]
audio pause
audio stop
audio goto TIME
audio goto code TIME
audio volume PERCENT
audio source auto|file|input
audio [status]
```

- `play FILE`: plays a file from its start. A name with blanks needs quotes. Without a name, it goes on after a pause.
- `pause` holds the position, and `stop` goes back to the start.
- `goto`: goes to a time in the file, or with `code` to a time code.
- `volume`: from 0 to 100.
- `source`: where `synchronize` gets its time code. `auto` is the file while it plays, and the input otherwise.
- Alone or with `status`, it reports.

Phosphor has no sound yet. It reads these commands, so that shows can be written with them, and says that they do nothing. A Digistar II does not have this command, and `phosphor check` points it out.

Shortest form: `au`.

## backaway

Moves the viewpoint back from the place of the observer.

```text
backaway [DISTANCE]
```

- The viewpoint goes back along the line from the zenith, so the place of the observer is seen from that far away, in the middle of the dome.
- Without a distance, or with 0, the viewpoint is the place of the observer again.

Qualifier: `/until TIME`.

```text
backaway 40 au /until +8
```

Shortest form: `ba`.

## body

Sets how a body of the solar system is shown.

```text
body NAME rendering off|dot|disk|phased
body NAME trail on|off
```

- NAME is the Sun, a planet, a moon, a comet, or an asteroid, as `mars`.
- `dot`: a dot. `disk`: a disk that faces the observer. `phased`: a disk lit on the side toward the Sun. `off`: nothing.
- `trail on`: a line follows where the observer saw the body pass. Its brightness is that of `set brightness trails`.

```text
body jupiter rendering dot
body jupiter trail on
```

Shortest form: `bo`.

## buttons

Programs the button box of the operator.

```text
buttons on|off
buttons level LEVEL
buttons all clear
buttons [LEVEL] NUMBER play FILE
buttons [LEVEL] NUMBER object NAME [FRAME]
buttons [LEVEL] NUMBER body NAME [dot|orrery|trail]
buttons [LEVEL] NUMBER level LEVEL
buttons [LEVEL] NUMBER pause
buttons [LEVEL] NUMBER label 'TEXT'
buttons [LEVEL] NUMBER clear
```

- NUMBER is a button, from 1 to 15. The 16th button always goes to the next level.
- LEVEL is a set of 15 buttons, counted from 1. Without it, level 1 is meant.
- `on` and `off`: lights the box or darkens it.
- `level LEVEL` alone: shows that level now.
- `all clear`: takes the label and the job from every button.
- `play`: a press plays the show.
- `object`: a press draws the object, or erases it if it is drawn. FRAME is as in `draw`, and `stellar` if left out.
- `body`: a press shows or hides the dot of a body of the solar system, its trail, or its orbit (`orrery`). Without a word, the dot is meant.
- `level`: a press goes to that level.
- `pause`: a press holds the show, and the next press lets it go on.
- `label`: the text on the button, three rows of six characters.
- `clear`: takes the label and the job from the button.

```text
buttons 3 label 'Mars  orbit'
buttons 3 body mars orrery
buttons 2 4 play tours/rings
```

Shortest form: `bu`.

## clear

Removes text from the dome.

```text
clear /dome SLOT
```

- SLOT is the line that `show ... /dome SLOT` wrote, from 1 to 4.
- Without `/dome`, nothing happens: the messages in the window stay.

Shortest form: `cl`.

## continue

Lets a held show go on.

```text
continue
```

It ends a pause, a fast run, and the waiting for a time code.

Shortest form: `co`.

## date

Sets the date of the sky, or how fast it passes.

```text
date MONTH DAY, YEAR [ad|bc] [H:M:S]
date JULIAN_DATE
date now
date today [H:M]
date rate DAYS
date step DAYS
date step DAYS /clock SECONDS
```

- A calendar date has the month as a word, the day, and the year. A time of day may follow; without it, midnight is meant. Dates before October 15, 1582, are in the Julian calendar.
- A single number is a Julian date.
- `now`: the present moment.
- `today`: today at that time of the site time zone, or at midnight.
- `rate`: days of the sky for each second of the show. 0 holds the date.
- `step` without `/clock`: moves the date by that much, once.
- `step` with `/clock`: the date jumps by that much every so many seconds, and the rate becomes 0.
- After the number of `rate` and `step`, `y` or `years` makes it years of 365.2425 days: `date rate 2y`.
- The date moves the bodies of the solar system. After a `reset`, it is noon of January 1, 2000.

Qualifiers: `/until TIME`, except for a `step` with `/clock`; `/relative` with `rate`.

```text
date July 20, 1969 20:17
date rate 30 /until +5
date step 1 /clock 0.5
```

Shortest form: `da`.

## declare

Creates an object.

```text
declare global NAME
declare local NAME
```

- `local`: the object belongs to this file, and goes when the file ends and its last change is complete.
- `global`: all files know the object, and it stays.
- A new object has no picture, unless its name is that of a standard object. Give it one with `adjust NAME definition`.
- Declaring a name again changes nothing.

Shortest form: `de`. See also: `man objects`.

## dials

Sets what the dials of the operator turn.

```text
dials on|off
dials COLUMN [COMMAND]
dials COLUMN scale AMOUNT
```

- COLUMN is 1 or 2. Each column has four dials, and a command gives one value to each dial from the top down.
- COMMAND is the beginning of a command whose values the dials turn: `attitude inertial`, `attitude inertial rate`, `attitude relative rate`, `goto cartesian`, `goto cartesian rate`, `goto spherical`, `goto relative rate`, `backaway`, `date`, `date rate`, `diurnal`, `set brightness`, `set brightness trails`, `set zenith`, or `set zenith rate`.
- For an object, it can also be `adjust brightness`, `adjust scale`, `adjust vectors` (the size on each axis), `adjust parameter`, `adjust frame`, or `adjust animate`.
- Without a command, the column keeps what it turns and changes only the object.
- `scale`: how far one turn goes, in degrees, light years, days, or percent.
- `on` and `off`: all dials work, or none.

Qualifier: `/object NAME`; without it, the dials turn the observer.

```text
dials 1 goto cartesian /object ship
dials 2 date rate
dials 2 scale 30
```

Shortest form: `dia`. At the start, the dials are on, with the inertial attitude in column 1 and its rate in column 2.

## diurnal

Lets the day pass: the Earth turns under the observer.

```text
diurnal RATE
```

- RATE is in days of the sky for each day of the show: 1 is the true pace, 60 shows an hour in a minute, and 0 ends it.
- The date moves on, and the zenith of the observer circles the pole.

Qualifiers: `/until TIME`; `/relative`.

```text
attitude terrestrial here
diurnal 600 /until +5
```

Shortest form: `diu`.

## draw

Shows an object on the dome.

```text
draw FRAME NAME
```

FRAME is the space the object is in:

- `stellar`: among the stars. The object is seen from the place and attitude of the observer.
- `obstinate`: fixed to the dome, whatever the observer does.
- `galactic`: turns with the sky, but comes no nearer when the observer travels.
- `precess`: as `galactic`, on the equator and equinox of the show date.

```text
draw stellar ship
draw obstinate title
```

Shortest form: `dr`. See also: `erase`.

## end

Ends the show file.

```text
end
```

- Nothing after it is read. The `end` of an include file ends only that file.
- Typed in the command window, it closes the window, as `exit` does.

Shortest form: `en`.

## erase

Takes an object off the dome.

```text
erase FRAME NAME
erase all
```

- FRAME is one of the words of `draw`. It must be there, but any of them erases the object.
- `all`: erases every object.
- The object keeps its picture, place, and settings, and can be drawn again.

Shortest form: `er`.

## face

Points the observer or an object at something, and keeps it there.

```text
face object NAME
face object STAR
face observer
face inertial RA DEC HEADING
face cartesian X Y Z
face spherical RA DEC DISTANCE
face stop
```

- The forward axis turns to the goal, the shortest way, and follows it as either moves.
- `object`: an object, a body of the solar system, or a star; see `man stars`.
- `observer`: for an object that is to face the observer.
- `inertial`: a fixed attitude, as in `attitude inertial`.
- `cartesian` and `spherical`: a place; see `man distances`.
- `stop`: ends the following.

Qualifiers: `/object NAME`; `/until TIME`, by when the turn is complete; `/roll ANGLE`, the heading to keep; `/roll rate ANGLE`, how fast the heading turns, in degrees a second.

```text
face object saturn /until +6
face observer /object title
face object ship /roll rate 10
```

Shortest form: `f`.

## goto

Moves the observer or an object.

```text
goto cartesian [rate] X Y Z
goto spherical [rate] RA DEC DISTANCE
goto relative [rate] FORWARD LEFT UP
goto object NAME
goto object STAR
goto stop
```

- `cartesian` and `spherical`: a place; see `man distances`.
- `relative`: a move from the present place along the own axes.
- `rate`: the distances are speeds, a second. For `spherical`, the place is the path of one second, in a straight line. A rate goes on until it is set to 0, `goto stop` ends it, or a later command gives a place.
- `object`: goes to the place of an object, a body of the solar system, or a star; see `man stars`. After going to a body, it moves along with the body.
- `stop`: ends the rates. With `/until`, the motion slows down to a stop by then.
- Between `tour begin` and `tour end`, the places make one smooth path.

Qualifiers: `/object NAME`; `/until TIME`.

```text
goto cartesian 0 0 12 /until +20
goto object mars /until 1:30
goto relative rate 0.5 0 0 /object ship
```

Shortest form: `g`.

## include

Reads the commands of an include file at this place.

```text
include FILE
```

- The file has the extension `.inc`. Its lines are read as if they stood here, and times go on from the line before.
- An include file may include others, up to a limit.
- It works only in a show file, not typed in the command window.

Shortest form: `inc`.

## initialize

Takes away pictures or memberships of all objects.

```text
initialize
initialize definitions
initialize memberships
initialize bodies
```

- `definitions`: every object loses its picture, except the objects that are built in.
- `memberships`: no object has members anymore.
- Without a word, both.
- `bodies`: the bodies of the solar system lose their pictures and members.

Shortest form: `ini`.

## lights

Controls the lights of the theater view. Only in Phosphor.

```text
lights house on|off
lights cove on|off
lights strobe
lights [status]
```

- `house`: the white lights of the room.
- `cove`: fades the colored lights around the dome up or down, in up to 10 seconds.
- `strobe`: one flash.
- Alone or with `status`, it reports the house and cove lights.

The lights never change the dome master, and a `reset` leaves them as they are. A Digistar II does not have this command, and `phosphor check` points it out.

Shortest form: `l`.

## main

Makes this file the main show.

```text
main
```

There is only one main file. When another file says `main`, the earlier main file ends.

Shortest form: `mai`.

## make

Is read and ignored.

```text
make ...
```

Phosphor accepts the line whatever follows, and does nothing with it.

Shortest form: `mak`.

## output

Sends time code to other devices. Phosphor has no such device.

```text
output [TIME] [/continuous]
output stop
```

The command is read, and nothing else happens.

Shortest form: `o`.

## pause

Holds the show.

```text
pause [TIME]
```

- With a time, as seconds or `M:S`, the show goes on by itself after that long.
- Without one, it holds until `continue` or the button of the operator.
- The lights and the lens cover still work in a pause.

Shortest form: `pa`.

## play

Starts another show file.

```text
play FILE [/clock SPEED]
```

- The new file runs beside this one, which goes on at once.
- `/clock`: how fast the new file runs through its times. 1 is normal, and the speed of the playing file multiplies with it.
- `play NAME.sf` plays the compiled show alone.

```text
play intro
play park/ride /clock 2
```

Shortest form: `pl`. See also: `man files`.

## pmoon

Sets up the Moon projector. Phosphor has none and only keeps the settings.

```text
pmoon [status]
pmoon reset
pmoon beam on|off
pmoon autoiris on|off
pmoon elevator up|down
pmoon SETTING NUMBER
pmoon attitude [rate] NUMBER NUMBER NUMBER
pmoon color NUMBER NUMBER NUMBER
pmoon setcolor NUMBER NUMBER NUMBER
```

- SETTING is `ambient`, `aureole`, `brightness`, `cutoff`, `cutangle`, `flatstart`, `flatend`, `iris`, `picture`, `scale`, `setstart`, or `setend`.
- Alone or with `status`, it reports what was set.
- Nothing on the dome changes.

Shortest form: `pm`. See also: `psun`.

## projector

Turns the beam on or off, and opens or closes the lens cover.

```text
projector beam on|off
projector lenscover open|close
```

- The cover takes 9.5 seconds to open or close, also in a pause.
- Phosphor starts with the beam on and the cover open, and a `reset` changes neither.

Shortest form: `pr`.

## psun

Sets up the Sun projector. Phosphor has none and only keeps the settings.

```text
psun [status]
psun reset
psun beam on|off
psun autoiris on|off
psun elevator up|down
psun SETTING NUMBER
psun attitude [rate] NUMBER NUMBER NUMBER
psun color NUMBER NUMBER NUMBER
psun setcolor NUMBER NUMBER NUMBER
```

The words and their effect are those of `pmoon`.

Shortest form: `ps`.

## reset

Returns an object, or everything, to its first state.

```text
reset [NAME]
```

- With a name: the object is back at the origin, with no turn, size 1, and brightness 100. Its motions, blinking, `focus`, `sharp`, and `draw` end. It keeps its picture and its members, and stays drawn.
- Without a name: the same for the observer and every object, and all objects are erased. The bodies of the solar system are hidden and lose their trails. The date is noon of January 1, 2000, and the dials are back at the top.
- What `save` named is left out, once.
- The beam, the lens cover, and the lights stay as they are.

Shortest form: `r`.

## save

Keeps an object through the next full reset.

```text
save [NAME]
```

- Without a name, the observer is kept: its place, attitude, and date.
- It holds for one `reset` only.

Shortest form: `sa`.

## set

Changes a setting of the show.

```text
set brightness PERCENT
set brightness trails PERCENT
set zenith [rate] YAW PITCH ROLL
set blink GROUP PERIOD ON [OFFSET]
set directory FOLDER
set showtime TIME [/pause] [/wait]
set advance TIME
set update MILLISECONDS
set target NAME
```

- `brightness`: the brightness of everything, as a whole percentage. At first, it is 100.
- `brightness trails`: that of the trails of bodies. At first, it is 50.
- `zenith`: tilts the scene on the dome, in degrees. Pitch leans its zenith toward the front of the dome. With `rate`, the angles are speeds, a second.
- `blink`: defines a blink group. Its objects are lit for ON seconds of every PERIOD seconds. OFFSET, in seconds, shifts when the period begins.
- `directory`: the folder where the names in this file start.
- `showtime`: runs the show fast up to that show time of the file. With `/pause` or `/wait`, it holds there.
- `advance`: the most show time that one picture may skip in a fast run. At first, it is 1 second.
- `update`: the time from one picture to the next. At first, it is 20, which is 50 pictures a second, unless the settings say otherwise.
- `target`: read, but without effect.

Qualifier: `/until TIME` with `brightness` and `zenith`.

```text
set brightness 0 /until +3
set blink 2 1.0 0.5
set directory /dsuser/park
```

Shortest form: `se`.

## show

Reports something to the operator, or writes it on the dome.

```text
show message 'TEXT'
show REPORT [UNIT] [NAME]
show REPORT star STAR
```

- `message`: the text appears with the show messages. One word needs no quotes.
- A report without a name is about the observer. The name may also be given with `/object NAME`.
- Reports on the show: `showtime`, `date`, `date rate`, `jed` (the Julian date), `zenith`, `backaway`, `update`, `synchronize`, `directory`, `blink`, and `info`.
- Reports that list objects: `globals`, `locals`, `draw` (those drawn), `stellar`, `obstinate`, `galactic`, `precess` (those drawn in that space), `bodies`, and `trails`.
- Reports on the observer or an object: `all`, `cartesian`, `spherical`, `resultant` (the place, counting the objects it is a member of), `inertial`, `celestial`, `brightness`, `scale`, `definition`, `memberships`, and `parent`.
- UNIT, for `backaway`, `cartesian`, `spherical`, and `resultant`: `ly`, `km`, `au`, or `miles`.
- Reports on a star: `english` (its name), `bayer`, `flamsteed`, `bs`, `hd`, `sao`, `gc`, `dm`, `starnumber`, `spectral`, `vmag`, `distance`, `parallax`, `ra`, and `declination`. See `man stars`.
- A word after `show` that is none of these is not an error, and the line does nothing.

Qualifiers: `/dome SLOT` writes the text on the dome for the audience, in line 1 to 4, until `clear /dome SLOT`; `/object NAME`; `/terminal` has no effect.

```text
show message 'Lights down' /dome 1
show spherical au /object ship
show distance star sirius
```

Shortest form: `sh`.

## stop

Ends the other show files that are playing.

```text
stop
```

- The file that says it goes on. Typed in the command window, it ends all files.
- What the files drew stays, and motions under way go on. `reset` clears the dome.
- A pause ends too.

Shortest form: `st`.

## synchronize

Ties the show to a time code.

```text
synchronize TIME [/wait]
synchronize follow|ignore|lock
```

- With a time: the time code is TIME at this moment, and runs on with the show.
- `/wait`: the file waits here until the time code reaches TIME. It does not wait if the code is past it, or if this is the first code of the show. A typed command never waits.
- `ignore`: later `synchronize` commands do nothing. `follow` and `lock` make them work again; in Phosphor the two are the same.

Phosphor has no time code from a device or a soundtrack yet, so the code starts with the first `synchronize` and runs with the show.

```text
synchronize 1:00:00 /wait
```

Shortest form: `sy`.

## tour

Joins `goto` commands into one smooth path.

```text
tour begin
tour end
```

- Each `goto` between the two is a place of the path, reached at the time of its `/until`.
- The path is a smooth curve through the places. It starts in the direction the object was moving in, and stops at the last place.
- Only `goto` belongs between them, and `phosphor check` points out anything else.

```text
0:10 tour begin
     goto cartesian 0 0 10 /until +10
     goto cartesian 5 0 10 /until +20
     goto object mars /until +40
     tour end
```

Shortest form: `t`.

## cd

Changes the folder where names start. Typed only.

```text
cd [FOLDER]
```

- `cd ..` goes up, and `cd` alone returns to the user files, `/dsuser`.
- The folder can also be an alias, as `ad:`.
- The prompt shows the folder. In a show file, `set directory` does the same for that file.

## edit

Opens a file in the editor. Typed only.

```text
edit NAME
```

- Without an extension, the first file that exists is opened: `.sfa`, `.inc`, `.vla`, or `.afa`.
- To begin a new file, write its extension too.

## exit

Closes the window. Typed only.

```text
exit
quit
```

`end` does the same when it is typed. If a file in the editor is not saved, the window stays open and says so.

## fade

Fades the dome out and resets everything. Typed only.

```text
fade
```

The brightness goes to 0 in a second. Then all show files stop, everything is reset, and the dials and the bodies of the solar system are as at the start.

## ls

Lists a folder. Typed only.

```text
ls [FOLDER]
```

- Without a name, the present folder is listed.
- Folders end in a slash. The names go down the columns, as many as fit in the window.
- `ls ad:` lists the standard objects.

## man

Explains a command or a topic. Typed only.

```text
man [NAME]
help [NAME]
```

- NAME is a command, shortened if you like by the rule for commands, or a topic.
- Without a name, all commands and topics are listed, each with a line on what it is for.
- `help` is the same command.
- Help, Language reference shows the whole reference in a window.

```text
man goto
help adj
man times
```

## pwd

Prints the present folder. Typed only.

```text
pwd
```
