# ratas

Bicycle drivetrain calculator in the browser. Give it chainrings and a cassette and it shows the gears, works out the best order to shift through them, and draws the result. It can also follow a Shimano Di2 over Bluetooth. *Ratas* is Finnish for sprocket.

Try it, with nothing to install: **[siikasmaa.github.io/ratas](https://siikasmaa.github.io/ratas/)**

![A 50/34 crankset and 11-34 cassette shifting through all sixteen gears of its sequence](docs/drivetrain.svg)

The drawing is to scale, the sprockets have the right number of teeth, and the cassette turns at the true ratio of each gear.

## Use

Enter the chainrings, the cassette, the tyre and your cadence. The setup is kept in the address, so a link shows the same drivetrain to someone else.

| Field | Examples |
| --- | --- |
| Chainrings | `50/34`, `48/35` or a single `40`, up to three rings |
| Cassette | a range such as `11-34`, or every cog: `11,13,15,17,19,22,25,28,32,36` |
| Tyre | `700x28`, `28-622`, `29x2.25`, or a measured `2105mm` |
| Cadence | rpm, from 20 to 250 |

A cassette range is looked up in a small catalogue of Shimano and SRAM 11- and 12-speed cassettes. A range that is not in the catalogue is filled in with evenly spaced steps. Write the cogs out to be exact.

### Gears

The chart gives the speed of every gear at your cadence. Cross-chained gears are dimmed, and hovering over a gear shows its ratio. Click one to select it.

### Shift sequence

A double has 24 gears on paper, but many overlap. ratas finds the single path from the lowest gear to the highest, the way the synchronised mode of an electronic groupset does: where to shift the front, and how many cogs the rear should move at the same moment. The gears of the sequence are outlined in the chart.

The path is chosen to use as few cross-chained gears as possible, then to keep the largest jump small, then to keep all jumps even.

### Drawing

The drawing shows the selected gear. The left and right arrow keys move along the shift sequence, up and down change chainring, and *tour the sequence* shifts through all of it. The SVG animates itself, with no script, so it also works in a README. The cranks turn at your cadence, six times slower than life so that the eye can follow the cassette and chain.

### Speed bands

The speed each gear of the sequence covers at ten rpm either side of your cadence. Where two bars overlap, either gear works.

![Speed bands of a 50/34 × 11-34 drivetrain at 80 to 100 rpm](docs/bands.svg)

## Di2 over Bluetooth

In Chrome or Edge, on a computer or on Android, the page can connect to a Shimano Di2 over Bluetooth (12-speed, or 11-speed with a wireless unit) and follow the bike. This part is **experimental**:

- It only listens. It reads the battery level, the model and firmware, the D-Fly buttons and whatever the bike reports. It never writes a setting, and it does not open the E-TUBE settings service.
- Shimano publishes none of this. The service layout and the D-Fly button reports come from the community projects listed below. It has not yet been confirmed on a bike by this project.
- Nobody has published where the gear position sits in the reports, so the page learns it: shift the bike, select the same gear on the page and press *Record*. After two or three gears it knows which byte to follow, and remembers it.
- *Download capture* saves everything the bike sent as a text file. If the page cannot find your gears, a capture attached to an issue is the way to fix that.

Before connecting, close E-TUBE PROJECT and shift once to wake the bike. Safari and Firefox have no Web Bluetooth, so this does not work on an iPhone.

Changing Di2 settings from the browser is where this is heading. See [Goal](#goal).

What is known about the protocol comes from [kelvkk/shimano-di2-media-controls](https://github.com/kelvkk/shimano-di2-media-controls), [moritzhoferer/Auuki](https://github.com/moritzhoferer/Auuki/pull/4), [r0adkll/cassette](https://github.com/r0adkll/cassette/pull/75) and [rpad300/KROMI_BIKECONTROL](https://github.com/rpad300/KROMI_BIKECONTROL).

## Trainer bench

The last section of the page connects to a smart trainer and sends it commands one at a time: target power and grade over the standard Fitness Machine Service, and gear ratio, target power and grade over Zwift's own protocol, which is what gives a trainer with a single sprocket its virtual gears. It shows what the trainer reports and keeps a log of every byte both ways to download. It is there to find out what a trainer takes, for the [cycling app](docs/cycling-app.md). Zwift's protocol is not published and comes from the projects listed in that document.

## Goal

The goal is to set up a Di2 entirely from the browser, so that the E-TUBE PROJECT app is no longer needed. The settings sit in a separate service that needs the bike's passkey and an authenticated session, so each setting is worked out from real captures before it is added.

- [x] Connect to a Di2 over Web Bluetooth
- [x] Read the battery level, model and firmware
- [x] Read the D-Fly button presses
- [x] Learn where the gear position sits and follow the bike
- [x] Save a capture of everything the bike sends
- [ ] Map the E-TUBE settings service from captures
- [ ] Authenticate with the bike's passkey
- [ ] Read the current settings
- [ ] Switch between manual, semi-synchronised and synchronised shifting
- [ ] Write the ratas shift sequence to the bike as its synchronised shift map
- [ ] Set multi-shift: how many gears and how fast
- [ ] Assign the switches and D-Fly channels
- [ ] Adjust the derailleurs
- [ ] Back up the settings to a file and restore them
- [ ] Check the components for errors
- [ ] Update firmware
- [ ] Change the passkey

## As a library

The calculations, the Di2 report decoding and the drawings are plain TypeScript with no dependencies. Add it with `bun add github:siikasmaa/ratas`.

```ts
import { parseDrivetrain, parseWheel, shiftSequence, speedAt } from "ratas";

const drivetrain = parseDrivetrain("50/34", "11-34");
const wheel = parseWheel("700x28");

for (const step of shiftSequence(drivetrain, wheel).steps) {
  console.log(step.gear.ring, step.gear.cog, speedAt(step.gear, 90).toFixed(1));
}
```

## What it does not know

- The wheel circumference is estimated from the tyre size as π × (rim + 2 × width). A real tyre squashes under load. Measure a roll-out and enter it as the tyre, such as `2105mm`, for exact speeds.
- Cross-chaining is a rule of thumb: the inner ring with the outermost cogs and the outer ring with the innermost. It is not a chainline calculation.
- The drawing has no derailleur, so the lower chain run is straight.
- The shift sequence is the one ratas considers best. Your groupset's own synchronised map may differ.

## Development

```sh
bun install
bun run web          # development server
bun run build:web    # static site in dist/
bun test
bun run typecheck
```
