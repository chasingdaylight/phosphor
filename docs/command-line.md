# The command line

`phosphor`, alone or with a show, opens [the window](window.md). Some of [the settings](settings.md) have an option for a single run; the table there names them. `phosphor --help` lists all options.

The program ends with code 0, with 2 after arguments that it does not understand, and with 1 if `phosphor check` found a line that is refused or a file that it cannot read.

## Open the window

- `--dome N` sets the size at which the dome master is drawn, 2048 pixels if not given.
- `--shot OUT.png` draws the window into a file instead of opening it: `--size W H` in pixels, `--at S` seconds into the show, `--type TEXT` typed into the command window first, `--full dome` or `--full theater` for one view alone, `--look HEADING PITCH` for where the visitor looks, in degrees, and `--eye X Y Z` for where the visitor stands, in meters from the middle of the floor (x to the left, y to the back, z up).
- `--link NAME` names the renderer, so that two windows with different names can run side by side.

## Write frames

`phosphor play SHOW.sfa OUTDIR --dsuser /path/to/dsuser` writes a show as dome master frames (`frame-NNNNNN.png`), then lists what it could not do.

- `--size N` sets the size of the frames, 1024 pixels if not given, and `--fps F` how many there are per second, 30 if not given.
- `--from S` begins writing at that second; the show still runs from its start.
- `--cpu` draws without the GPU.
- `--white` draws white instead of the color of the phosphor, and `--site LAT LON` sets where the theater is.
- `--beam PERCENT` sets the line thickness and `--exposure E` the brightness. The defaults are the values saved by the window, or 100 and 0.6.
- `--to S` ends at that second; otherwise the show runs to its end, at most two hours.

Each frame carries its SMPTE time code in the lower left corner, outside the dome, under `Render SMPTE` and the rate, as in the window. With it, a frame can be matched to the time code of a soundtrack or a video. `--no-labels` leaves the labels out.

- The code counts the frames at the rate of `--fps`, from zero at the start of the show. Once the show gives a time code with `synchronize`, the code goes on from that one.
- At 23.976, 29.97, and 59.94 frames per second, the code is the one of that rate. For 29.97 and 59.94, it is drop-frame (`DF`, with a semicolon before the frames) or not (`NDF`), as the drop-frame setting of the window says.
- At any other rate that is not a whole number, the frame numbers begin anew with each second, and the label shows the rate to three decimals.
- If the sync rate in the settings is another rate than that of the frames, the upper left corner has the same moment as a code at that rate, under `Sync SMPTE`.
- The text grows with the frames, up to a limit. A label that would not fit beside the dome, as in frames of a few hundred pixels, is left out.

`OUTDIR/frames.csv` lists the frames, with or without labels: the file name, the show time in seconds, the render time code, and the sync time code.

## Render models

`phosphor still OUT.png [options] MODEL...` renders a still dome master from the origin.

- `--size N` sets the size of the picture, 2048 pixels if not given, and `--fov DEGREES` how much of the sky it shows, 180 if not given.
- `--up X Y Z` is the direction at the center, and `--front X Y Z` the one at the bottom of the picture.
- `--focus F`, `--exposure E`, and `--white` set the beam.

## Check a show

`phosphor check SHOW.sfa...` lists the lines that Phosphor refuses, each with its line, column, and reason, such as that `s` is too short and could be `scale` or `sharp`. The reasons mark words of the show and keywords with backticks. It also tells how a show and its `.sf` go together.

It also lists lines that Phosphor accepts, but the Digistar compiler did not:

- an object that is not declared, standard objects included, or is declared twice;
- a `/until` without a proper time;
- anything but `goto` in a tour;
- a missing quote, or words after the end of a command;
- a qualifier without a blank after a file name (`play show/clock 2`);
- [a command that only Phosphor has](shows.md#only-in-phosphor).

## Read a whole folder

`phosphor scan DIR` reads every model, animation, and show under a folder and counts the outcomes.

## Tell another program what it must know

`phosphor facts` prints, as JSON, the numbers of the messages of `phosphor renderer`, and the beam of a new theater with the range of its width. The Blender add-on asks for it when it starts, so that it has no copies of these that could differ from the program.

## Draw for another program

`phosphor renderer` draws for another program over standard input and output. [The Blender add-on](blender.md) uses it. The binary messages are the same as between the window and its renderer; see `src/link/message.zig`.

- `--dsuser DIR` and `--ad DIR` override the settings, and `--cpu` draws without the GPU.
- Each message is little-endian and has its length before it. The other program asks for the records of a model, loads a show, or asks for a frame, and gets one answer each time: the records, the length of the show with what it could not do, the picture, or the reason for a refusal.
- The other program controls the time: a frame names its second of the show. It also has the size of the picture (16 to 16384 pixels), the brightness, width, and saturation of the beam, and dots and lines of its own to draw over the show.
- The picture is a square dome master: rows from the bottom, with red, green, blue, and alpha bytes.
