# The command line

`phosphor`, alone or with a show, opens [the window](window.md). Most of [the settings](settings.md) have an option for a single run. `phosphor --help` lists all options.

## Write frames

`phosphor play SHOW.sfa OUTDIR --dsuser /path/to/dsuser` writes a show as dome master frames (`frame-NNNNNN.png`), then lists what it could not do.

- `--cpu` draws without the GPU.
- `--beam PERCENT` sets the line thickness and `--exposure E` the brightness. The defaults are the values saved by the window, or 100 and 0.6.
- `--to S` ends at that second; otherwise the show runs to its end, at most two hours.

## Render models

`phosphor render OUT.png [options] MODEL...` renders a still dome master from the origin.

## Check a show

`phosphor check SHOW.sfa...` lists the lines that Phosphor refuses, each with its line, column, and reason, such as `'s' is too short; it could be scale or sharp`. It also tells how a show and its `.sf` go together.

It also lists lines that Phosphor accepts, but the Digistar compiler did not:

- an object that is not declared, standard objects included, or is declared twice;
- a `/until` without a proper time;
- anything but `goto` in a tour;
- a missing quote, or words after the end of a command;
- a qualifier without a blank after a file name (`play show/clock 2`);
- [a command that only Phosphor has](shows.md#only-in-phosphor).

## Read a whole folder

`phosphor scan DIR` reads every model, animation, and show under a folder and counts the outcomes.

## Draw for another program

`phosphor renderer` draws for another program over standard input and output. The Blender add-on uses it. The binary messages are the same as between the window and its renderer; see `src/link/message.zig`.
