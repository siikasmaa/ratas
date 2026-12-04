# MyWhoosh bridge

An iPhone and iPad app that turns the shifters of a Shimano Di2 into a controller for MyWhoosh. The paddles change MyWhoosh's virtual gears and the real derailleur stays where it is. The other buttons can be given other MyWhoosh actions. A Zwift Click v2 works as a second controller, with or without the Di2. Every button of every controller can be given its own action.

This is a working plan. It says what exists, what has been checked and what comes next.

## How it works

```
Di2 shifters ──Bluetooth LE──▶ Ratas app ──OpenBikeControl over TCP──▶ MyWhoosh
   D-Fly reports                press → button                         shifts its own gears
Zwift Click ───Bluetooth LE──▶
   two pucks, ten buttons
```

- **Di2.** A paddle that is assigned to a D-Fly channel in E-TUBE PROJECT stops moving the derailleur and reports its presses over Bluetooth instead: characteristic `2ac2` of service `18ef`. There are four channels, and each tells a short, a long and a double press apart.
- **Zwift Click.** A Click v2 is two pucks, each a Bluetooth device of its own: the left has four arrows and minus, the right has A, B, Y, Z and plus. A puck reports nothing until `RideOn` is written to it, and then notifies which buttons are held. Sent without a key, the greeting leaves the reports unencrypted. The layout comes from [BikeControl](https://github.com/jonasbark/swiftcontrol).
- **The lock.** Zwift locks the left puck. About a minute after the greeting it says it has stopped, unless the Zwift app has connected to it in the last day or so. The right puck is not locked.
- **MyWhoosh.** From version 5.7 it takes button presses over [OpenBikeControl](https://github.com/OpenBikeControl/openbikecontrol-protocol). The controller advertises `_openbikecontrol._tcp` over Bonjour and listens on a TCP port, and MyWhoosh connects to it. A press is three bytes, such as `01 01 01` for shift up, followed by the release `01 01 00`.
- **Gears.** MyWhoosh does the virtual shifting itself (MyShift, 30 gears, shown at the bottom right of a ride). The app never talks to the trainer.

Nothing comes back from MyWhoosh except the list of buttons it takes, so the app cannot know the current gear.

## Decisions

- **iPhone and iPad, no tvOS.** tvOS has no multitasking and drops Bluetooth connections when an app leaves the foreground. For MyWhoosh on an Apple TV, the app runs on a phone on the same Wi-Fi.
- **The paddles are set to D-Fly by hand** in E-TUBE PROJECT, and set back before riding outside. Doing it from the app needs the authenticated settings service, which is the open part of the [goal in the README](../README.md#goal).
- **Bluetooth and protocol logic live in a Swift package**, `apple/RatasKit`, ported from `src/di2.ts` and `src/obc.ts`. Both sides read the same files in `fixtures/` in their tests, so the two decoders cannot drift apart.

- **The lock is not worked around.** The app shows a locked puck as locked and says to connect it in Zwift once. BikeControl can have Zwift unlock a puck through it, or restart the puck every minute; neither is published in full. Until the left puck is unlocked, B on the right puck can be given Shift down.
- **The Click v2 only.** `src/zwift.ts` also decodes the original Click, which has its own service and greeting, but the app does not look for one.
- **The pucks' buttons are passed on as held and let go**, not as taps, because a puck says both. The Di2 only says that a press happened.

## Layout

| Path | What |
| --- | --- |
| `src/obc.ts` | OpenBikeControl messages in TypeScript |
| `src/zwift.ts` | Zwift Click reports in TypeScript |
| `web/click.ts` | The Click section of the web page, for seeing what a puck reports from Chrome |
| `scripts/obc-spike.ts` | A fake controller on the Mac, driven from the keyboard |
| `fixtures/` | Test data shared by the Bun and Swift tests |
| `apple/RatasKit` | Swift package: D-Fly decoder, press tracking, mapping, Zwift Click decoder, OpenBikeControl |
| `apple/Ratas` | The app: `AccessoryCentral` (Bluetooth, one for the Di2 and one for each puck), `ControllerServer` (Bonjour and TCP), `Bridge` (joins them), `RatasApp` (the screen), `Controllers` (the drawings of the pucks and the D-Fly channels, where the actions are chosen) |
| `apple/Ratas.xcodeproj` | Written by hand. The `Ratas` folder is synchronised, so new files need no project change |

## Working on it

Xcode is needed, with its licence accepted (`sudo xcodebuild -license`). When Xcode is not the active developer directory, put `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in front of the Swift commands.

```
bun install
bun run typecheck && bun test
swift test --package-path apple/RatasKit
xcodebuild -project apple/Ratas.xcodeproj -scheme Ratas -destination 'generic/platform=iOS' \
  -derivedDataPath apple/.build/xcode CODE_SIGNING_ALLOWED=NO build
```

To run on a device, open `apple/Ratas.xcodeproj` and run. The first time, the device has to be plugged in to be paired and to switch on Developer Mode; after that it can run over Wi-Fi.

The spike needs macOS and a real terminal, not piped input:

```
bun scripts/obc-spike.ts
```

In MyWhoosh: the Connection screen, the OpenBikeControl icon, Yes, then pick the controller. `k` and `i` shift.

## State

- [x] **MyWhoosh takes OpenBikeControl presses.** Checked with the spike from a Mac: MyWhoosh found it, connected and changed gear.
- [x] **Swift package.** Decoders ported, tests pass against the shared fixtures.
- [x] **App written.** It finds and remembers a Di2, advertises to MyWhoosh, maps each channel's short, long and double press to an action, and builds for a device.
- [x] **Zwift Click v2 written.** Decoder with shared fixtures, and the app finds each puck, greets it, maps its buttons and shows a locked puck as locked. It builds for a device and the screen has been looked at in the simulator, where there is no Bluetooth.
- [x] **Controllers drawn.** The screen draws both pucks and the four D-Fly channels. A button shows its action, lights up when pressed and opens the list of actions.
- [ ] **App run on a device.** It has not been started once.
- [ ] **D-Fly decoding confirmed on a bike.** See the open questions.
- [ ] **Zwift Click confirmed on the pucks.** See the open questions.

## Next

1. **MyWhoosh on the same device.** Connect MyWhoosh to Ratas on the iPad and use the Shift up and Shift down buttons on the Ratas screen. This checks that Bonjour and the connection work within one device, without the bike.
2. **Di2.** Assign two paddles to D-Fly channels, tap *Find my Di2* and press a shifter to wake the bike. *Last press* and *Last report* at the bottom of the screen should follow the paddles.
3. **Zwift Click in Chrome.** `bun run web`, open the page in Chrome on the Mac and connect each puck in the Zwift Click section. The buttons should light up by name and the reports are listed. This settles the open questions about the pucks before the app is on a device.
4. **Zwift Click in the app.** Close Zwift and Zwift Companion, find each puck and press its buttons. They should light up in the drawing and shift.
5. **Background.** Shift with MyWhoosh in front. Start Ratas from the home screen for this, not from Xcode, because the debugger keeps a background app awake. If it fails, try Split View and Slide Over and note which case fails.
6. **Fix what the first five find.** Likely places: press detection in `DflyTracker`, the listener after a long time in the background, the scan filters in `AccessoryCentral`.
7. **Hold to keep shifting.** A long press of a paddle sends one shift now. A held puck button is passed on as held; whether MyWhoosh keeps shifting on that is not known.
8. **Status and recovery.** Show when the bike or MyWhoosh has dropped, and make both come back unaided.
9. **An icon and TestFlight.**
10. **Later.** Unlocking the left puck without Zwift. A phone layout for the Apple TV case, and assigning and restoring D-Fly channels from the app.

## Open questions

- **How does the bike report a press?** `DflyTracker` assumes a channel's byte is a state in the high bits and a count in the low nibble, and treats a byte that changes into a pressed state as one press. Nobody has checked this on a bike. A few *Last report* values from real presses, or a capture from the web page, settle it.
- **Does the first press after connecting get lost?** The tracker ignores the first report so that a stale one cannot shift. If the bike only reports on presses, that costs the first press.
- **Does the Di2 advertise in a way the scan finds?** The scan keeps devices with Shimano's company identifier or the `18ef` service in their advertisement.
- **Do the pucks advertise in a way the scan finds?** The scan keeps devices whose manufacturer data starts with Zwift's company identifier and the puck's type: `4a 09 0b` for the left and `4a 09 0a` for the right. BikeControl marks the two types as unconfirmed.
- **Which bit is which button?** BikeControl has two tables that disagree. The one used here is the one it sends to Zwift when it plays a controller.
- **Is the right puck really free?** BikeControl keeps it awake with something it does not publish, which may involve the left puck being near.
- **Does a puck show its service at all while locked?** A Zwift Ride with new firmware hides it. A puck that does would connect and stay silent, with nothing under *Last reports*.
- **What does MyWhoosh do with a held shift button?** One shift, or one after another.
- **Does iOS keep the TCP listener alive in the background?** The Bluetooth background mode wakes the app for every report, and `ControllerServer.start()` runs again on each return to the foreground, but a listener lost while in the background is not restarted until then.
- **Which buttons does MyWhoosh take?** It says so when it connects, and the mapping screen lists only those. What the list contains has not been written down yet.

## Known limits

- Four D-Fly channels, so at most four buttons, each with three kinds of press.
- The original Zwift Click and the Zwift Play are not found.
- The left puck needs the Zwift app about once a day.
- No gear display in the app.
- The bundle identifier `com.siikasmaa.ratas` was picked without checking it against the developer account.
