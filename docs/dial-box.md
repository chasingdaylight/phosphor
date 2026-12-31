# The dial box

Historically, the Digistar workstations shipped with a SunDials rotary encoder box as a hardware control surface to control different parameters of projection in real time, such as rotating the sky interactively.  If you have access to one of the hardware boxes and would like to use it with Phosphor, it supports a serial connection to a legacy SunDials box just as the original system did.

> **Caution:** If you have one of these boxes but lack the original power supply it came with, note that **the DB9 connector on SunDials boxes is not a standard RS-232 serial port, does not have a standard pinout, and connecting it to a serial port directly may damage the box.**

Luckily, a makeshift custom power supply/serial pass-through can be constructed somewhat affordably and easily without any soldering necessary.  Instructions on how we constructed this follow.

## Model details

Our box is the model DLS80-1012, part 370-1223-01. It has eight dials, no power supply of its own, and a male DB-9 connector that carries both the power and the data.

> **Caution:** the supply runs on wall power, which can kill. Work on it only while it is unplugged, and keep its enclosure closed while it is plugged in. Be mindful that the exposed screw terminals are live when the box is powered, so care must be taken not to touch them yourself or with tools while powered, and cable management inside your enclosure is important to reduce risk of dislodged objects shorting connections between the screw terminals.

## Parts

| Part | Ours |
| --- | --- |
| Plastic enclosure | [LeMotech ABS junction box, IP65, 200 x 155 x 80 mm](https://www.amazon.com/dp/B075DKNQSM) (7.9 x 6.1 x 3.1 inches) |
| Power supply with +5, +12, and -12 V | Mean Well RT-50B ([datasheet](https://www.meanwell.com/Upload/PDF/RT-50/RT-50-SPEC.PDF)) |
| Latching power switch | [APIELE 22 mm push button, one normally open and one normally closed contact](https://www.amazon.com/dp/B0CWQXMGPB), with a ring lamp for 110 to 220 V AC and plug-in wires |
| 2x 12 V fans | [Noctua NF-A4x10 FLX](https://www.amazon.com/dp/B009NQLT0M): 40 x 10 mm, 3-pin plug, 0.05 A each |
| Fan power splitter | [StarTech TX3SPLITTER](https://www.amazon.com/dp/B000E9ZQBU): 6 inches, one 3-pin fan plug to two |
| 2x jumper wires with at least one Dupont pin at one end | Dupont, male to male |
| 2x female DB-9 screw terminals or pigtails | [DB-9 female to bare wire cables, 9 wires](https://www.amazon.com/dp/B0DBKRQDT5), with the colors listed below |
| 16/3 Power cord with three bare wires | Any |
| 3x in-line fuse holders with 1 A fuses | Any |
| Lever connectors: 5x two-way, 3x three-way, one five-way | Wago 221 kit |
| 2x short 16 AWG wires for the wall power side | Offcuts of the power cord |
| Additional low-voltage connection wire | 22 AWG |
| Fan grilles | [40mm dust filter fan grilles](https://www.amazon.com/dp/B075Q6FTMR) |
| Double-sided tape (PSU mount) | VHB tape |
| Electrical tape (to insulate unused wires) | any |
| Fan mounting screws | 4x M4x20 with nuts (two per fan) |
| Optional: USB to RS-232 adapter (standard male DB-9) | [USB to RS-232 adapter cable](https://www.amazon.com/dp/B0007T27H8) |

Any USB to RS-232 adapter should work, whatever its brand or chip. Only the kind with TTL levels (3.3 or 5 V), made for microcontroller boards, is wrong: the dial box sends at RS-232 levels, down to about -5 V, which can damage such an adapter.

## Tools

- Multimeter
- Phillips screwdriver
- Wire cutters/strippers
- Drill (for fan mounting holes) and bit (depends on fan screw size)
- Utility knife (to cut holes in rubber seals)

My fan mounting screws use a 2 mm hex key and needed needle-nose pliers to attach the nuts.

If you need to open the SunDials box, a 1.5 mm hex key is necessary.

## Pinout of the box

![The board of the dial box, with the pins of its connector and the two serial chips labeled](images/dial-box-board.jpg)

| Pin | Use | Leads to |
| --- | --- | --- |
| 1 | +12 V in | U8, pin 8 |
| 2 | Not checked | |
| 3 | +5 V in | U9, pin 1 |
| 4 | Ground | U8, pin 4, and U9, pin 4 |
| 5 | Serial out | U8, pin 7 |
| 6 | -12 V in | U8, pin 5 |
| 7 | No use found | |
| 8 | Serial in | U9, pin 7 |
| 9 | No use found | |

U8 is a uA9636A, and U9 is a uA9637A. We found the pins with a continuity tester between the connector and these chips.

- **Check your own box first.** A [published pinout](https://www.mail-archive.com/cctalk@classiccmp.org/msg34805.html) of the similar SGI box, DLS80-1022, has -12 V on pin 9 and serial in on pin 7.
- **Never use an ordinary serial cable** between the box and a computer. It would put the supply voltages on the serial port.

## Wiring

![The wiring from the wall plug to the supply, the dial box, and the USB adapter](images/dial-box-wiring.png)

Colors refer to our specific DB9 pigtail; your cable colors may vary.  The two DB9 cables have the same colors, but not the same uses on either end:

| Pin | Color | Box cable | Adapter cable |
| --- | --- | --- | --- |
| 1 | Black | +12 V | (N/C) |
| 2 | Brown | (N/C) | Receive |
| 3 | Red | +5 V | Transmit |
| 4 | Orange | Ground | (N/C) |
| 5 | Yellow | Serial out | Ground |
| 6 | Green | -12 V | (N/C) |
| 7 | Blue | (N/C) | (N/C) |
| 8 | Gray | Serial in | (N/C) |
| 9 | White | (N/C) | (N/C) |

Insulate every wire without a use (N/C), each by itself. Black is not ground here, and wires of the same color do not belong together: the two yellow wires have different uses, and the red wire of the box cable is +5 V, while the red wire of the adapter cable is its transmit line.

The two serial lines cross over between the cables:

| Box cable | Joined at | Adapter cable |
| --- | --- | --- |
| Yellow, serial out (pin 5) | W5 | Brown, receive (pin 2) |
| Gray, serial in (pin 8) | W9 | Red, transmit (pin 3) |
| Orange, ground (pin 4) | W4 | Yellow, ground (pin 5) |

Serial out and ground are enough to read the dials. Serial in is only needed to send the box a command.

The supply gets a little warm in a closed enclosure, so two fans sit in its wall. Both plug into the splitter, and the two jumper wires lead from the splitter to +12 V (W2) and COM (W4). Together the fans draw 0.1 A, so they share the fuse of the +12 V output.

The power switch sits in the enclosure wall too, in the line wire of the cord. In our model, its lamp is made for wall power, so it goes between line and neutral after the switch, and it is lit while the supply has power.  Colors below apply to our specific switch model.

| Switch wire | Use | Joined at |
| --- | --- | --- |
| Blue, either one | Switch contact | W6, with the black wire of the cord |
| Blue, the other | Switch contact | W7, with a short wire to AC/L |
| Red | Lamp | W7 |
| Black | Lamp | W8, with the white wire of the cord and a short wire to AC/N |
| Yellow, both | Second contact, no use | Insulate each by itself |

## Building

Everything but the dial box and the computer goes inside the enclosure: the supply, the fuses, every lever connector, and the serial joins. Only three things leave it: the power cord, the box cable, and the adapter cable. The fans and the power switch sit in its wall.

Work with the cord unplugged. After the supply has been on, unplug it and wait a minute before touching anything inside.

### 1. Map the two cables

1. Label one DB-9 cable for the box and the other for the adapter.
2. With the meter on continuity, find the wire of each pin. The pin numbers are molded into the face of the connector, and a bit of wire pushed into a hole helps the probe reach.
3. Compare with the color table above, and write down the colors of your own cables if they differ.
4. Tape the end of every wire without a use, each by itself: pins 2, 7, and 9 of the box cable, and pins 1, 4, and 6 to 9 of the adapter cable.

### 2. Prepare the enclosure

1. Decide where the supply, the two fans, and the switch go, with the screw terminals of the supply facing open space and nothing over its vents.
2. Our enclosure already has 36 mm holes closed by rubber seal plugs. Take the plugs out of two of them for the fans, and drill two mounting holes beside each of these holes. Do this before anything is inside, and clear out the shavings.
3. Cut a hole in four of the rubber seal plugs with the utility knife. Three are for the power cord and the two DB-9 cables, each a little smaller than its cable, so that the plug grips it. The fourth is a 22 mm hole for the switch.
4. Mount each fan over its hole with its grille on the outside, with two screws and nuts. One fan blows in, and the other blows out: the arrows on the fan frame show the direction.
5. Mount the switch in its seal plug with its nut, and plug its wires in.
6. Fix the supply down with the tape.

### 3. Wall power

1. Find out with the meter which wire of the cord goes to which blade of the plug: black to the narrow blade (line), white to the wide one (neutral), and green to the round pin (earth).
2. Lead the cord in through its seal plug. Leave the green wire a little longer than the other two, so that it would pull loose last.
3. Check with the meter that the two blue wires of the switch connect only while the button is in.
4. Green goes straight to terminal 3 (FG) of the supply.
5. Join the rest in three lever connectors:

   | Connector | Size | Holds |
   | --- | --- | --- |
   | W6 | Two-way | Cord black, and one blue switch wire |
   | W7 | Three-way | The other blue switch wire, the red switch wire, and a short wire to terminal 1 (AC/L) |
   | W8 | Three-way | Cord white, the black switch wire, and a short wire to terminal 2 (AC/N) |

6. Tape the end of each yellow switch wire by itself.

A switch with a 12 V lamp must not be wired this way. Leave no stray strands at the terminals, and tug each wire in its connector.

### 4. Low voltage

1. Cut the wire loop of each fuse holder, so that it has two ends.
2. Connect one end of a fuse holder to each of terminals 5 (-12 V), 6 (+12 V), and 8 (+5 V), and a plain wire to terminal 7 (COM). COM gets no fuse.
3. Lead the box cable in through its seal plug, and join:

   | Connector | Size | Holds |
   | --- | --- | --- |
   | W1 | Two-way | Fuse holder of -12 V, and box cable green (pin 6) |
   | W2 | Three-way | Fuse holder of +12 V, box cable black (pin 1), and the fan jumper wire for + |
   | W3 | Two-way | Fuse holder of +5 V, and box cable red (pin 3) |
   | W4 | Five-way | The COM wire, box cable orange (pin 4), adapter cable yellow (pin 5), and the fan jumper wire for - |

4. Fit the 1 A fuses.

### 5. Fans

1. Plug both fans into the splitter.
2. Find out with the meter which contact of the splitter plug leads to the red fan wires.
3. Push a jumper wire pin into that contact, and put its other end in W2. Do the same from the contact of the black fan wires to W4.
4. Tug each jumper wire to check that its connector holds the pin.

### 6. Serial lines

Lead the adapter cable in through its seal plug. Its yellow wire (ground) is already in W4. Join the two serial lines:

| Connector | Size | Holds |
| --- | --- | --- |
| W5 | Two-way | Box cable yellow (serial out, pin 5), and adapter cable brown (receive, pin 2) |
| W9 | Two-way | Box cable gray (serial in, pin 8), and adapter cable red (transmit, pin 3) |

Keep the low-voltage wires and the serial lines away from the wires of the cord and the switch, and tie the bundles down so that nothing can reach the screw terminals.

### 7. Checks before the first power

Still unplugged, with the meter on continuity:

- The round pin of the plug connects to the metal of the supply.
- Neither flat blade connects to the round pin.
- The two flat blades do not connect to each other with the button out.
- COM is not shorted to any of the three outputs.

### 8. First power

1. Leave the dial box and the adapter unplugged from their cables. Close the lid, plug the cord in, and press the switch. Its ring lights, and the fans turn.
2. Measure at the holes of the box cable connector, with the black probe on pin 4:

   | Pin | Expect |
   | --- | --- |
   | 1 | +10.8 to +13.2 V |
   | 3 | +4.75 to +5.25 V |
   | 6 | -10.8 to -13.2 V |

   Pins 2, 7, and 9 should show nothing. If a value is off, or a fuse blows, switch off and find the fault first.
3. Switch off, plug the dial box into its cable, and switch on.
4. Plug the adapter into its cable and into the computer.

## Using it with Phosphor

1. Plug the adapter into the computer, and switch the supply on.
2. In File, Settings, choose the port of the adapter under `Dial box: serial port`, such as `COM3`. The list has the serial ports that the computer has at that moment; Device Manager shows which one is the adapter. `None` turns the dial box off, and it is off at first.
3. Press `Test` beside it. Phosphor asks the box to test itself, and says within a second whether a dial box replied, nothing replied (is the box switched on?), or something else did. The window keeps running meanwhile.
4. Press OK. The command window then says `The dial box: COM3 is open.` From then on, the box turns [the dials of the window](window.md#the-dials): its left column is the left column there, from the top down.

- A full turn of a dial on the box is a full turn of the dial in the window. How far that moves a value is up to the show, as with the mouse.
- The port is saved with the other [settings](settings.md) as `PHOSPHOR_DIALBOX_PORT`, so Phosphor opens it again at the next start.
- If the port is missing or another program has it, the command window says so, and Phosphor tries again every second. It does the same when the adapter is unplugged, so you can plug it back in at any time.
- The box may be switched off and on while Phosphor runs. Phosphor cannot tell whether a box is on: an open port only means that the adapter is there.
- While `Dials On` is off, or a show has the dials off, turns of the box do nothing and are not saved up.

## Serial protocol

9,600 baud, 8 data bits, no parity, and 1 stop bit. The box sends by itself, without a command, and only while a dial moves, one report for each count. Each report has three bytes:

| Byte | Content |
| --- | --- |
| 1 | The dial, `0x80` to `0x87` |
| 2 and 3 | How far it moved since its last report: a signed 16-bit integer, big endian, positive for clockwise |

With the box upright, the dials are:

| Left column | Right column |
| --- | --- |
| `0x80` | `0x84` |
| `0x81` | `0x85` |
| `0x82` | `0x86` |
| `0x83` | `0x87` |

- For example, `80 00 01` is one count clockwise on the first dial, and `80 FF FF` is one count back.
- **One full turn is 256 counts:** four for each of the 64 slots of a disc. We measured 2,560 over ten turns and 5,124 over twenty.
- A dial can jitter by a count or two when it is touched, let go, or turned back. When the box is switched on, several dials can each send one stray count.
- The second or third byte can also be `0x80` to `0x87`. To find the start of a report, wait for a pause: a report takes about 3 ms.

The protocol of the box has an initialization command, the three bytes `90 00 0A` (observed on the serial line), which Phosphor sends each time it opens the port. The command makes the box collect its counts: a moving dial then sends one report about every 33 ms, with the sum of its counts since the last one, in the same format. There is no answer to the command; it only activates this scheduled aggregate mode. The box goes back to one report for each count when it is switched off and on.

The box also tests itself on the command `10 00 00`. One that works answers with the two bytes `01 02`; ours took 0.2 seconds. It then reports no turns until the command `1F 00 00` resets it to how it is after switching on. That command answers with the byte `5A`, except right after the test: then the box resets without answering. The `Test` button of the settings sends these two commands, and Phosphor then sends `90 00 0A` again.

Phosphor therefore sends `90 00 0A` again, at most once a second, when one dial sends more than six reports within 100 ms, which only a box that was switched off and on does. It also sends it after a byte that belongs to no report, and after a report that is cut short or has more than 1,024 counts; such a report is dropped.
