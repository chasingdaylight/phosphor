# The command line

`phosphor` alone, or with a show, opens [the window](window.md), which has options of its own; most of [the settings](settings.md) have one too, for a single run.

## Write frames

`phosphor play SHOW.sfa OUTDIR --dsuser /path/to/dsuser` runs a show and writes dome master frames (`frame-NNNNNN.png`), then lists what it could not do. It draws on the GPU if there is one (`--cpu` for the processor) and writes the files on several cores. `--beam PERCENT` sets the thickness of the lines and `--exposure E` their brightness, as in the window; without them, it takes what the window saved, or 100 and 0.75. Without `--to` it runs to the show's end, at most two hours.

## Render models

`phosphor render OUT.png [options] MODEL...` renders a still dome master from the origin.

## Check a show

`phosphor check SHOW.sfa...` lists the lines that are refused, and those that Phosphor takes, but the Digistar's compiler did not: an object that is not declared, one declared twice, a `/until` without a proper time, anything but `goto` in a tour, a missing quote, words after a command's end, a qualifier without a blank after a file name (`play show/clock 2`). The standard library's objects have to be declared too. Each comes with its line, column and reason, such as `'s' is too short; it could be scale or sharp`. It also tells how a show and its `.sf` go together.

## Read a whole folder

`phosphor scan DIR` reads every model, animation and show under a folder and counts the outcomes.

## Draw for another program

`phosphor serve` draws for another program over standard input and output. The Blender add-on uses it, so Blender's pictures are the program's own.
