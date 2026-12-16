# Cycling app

Ratas becomes its own indoor cycling app for iPad and Apple TV: it drives the trainer, simulates the ride, draws a low-poly world and takes the Di2 shifters and Zwift Click as its controls. The [MyWhoosh bridge](mywhoosh-bridge.md) stays in the app as a mode until this replaces it.

This is a design in progress. It says what has been decided, what was checked and how, and what is still open.

## Decisions

- **One app, same repo.** The Xcode project in `apple/` is reworked in place. One target builds for iPhone, iPad and Apple TV.
- **iPad first, Apple TV second.** The devices to hold up on are an iPad mini 6 (iPadOS 26.5) and an Apple TV 4K with Ethernet (tvOS 27.2), which is the third generation or later and so has at least the mini's chip. The deployment target is 26.0 on both.
- **Solo and offline.** No accounts, no servers, no other riders. Nothing in a ride needs the network. Bots and ghosts are an option, and they run on the device.
- **Helsinki is the built-in world.** A GPX file can be ridden as well.
- **Two ways to ride: gears or ERG.** ERG holds a target power and is available in any ride, with no workout needed. A workout starts in ERG.
- **Rides are saved to Apple Health.** HealthKit is the record. A file export is secondary.
- **Apple's own frameworks first.** RealityKit, HealthKit, SwiftUI, AVKit, CloudKit. No game engine and no third-party packages unless there is no other way.
- **Other apps' sound wins.** When music or a film plays, Ratas is silent.

## The trainer

The trainer is a Wahoo KICKR Core 2 on firmware 3.5.4 with a Zwift Cog: one sprocket, no cassette. So the gears have to be virtual, and they are the centre of the gears mode.

```
Di2 shifters ──BLE──▶                 ──BLE or Wi-Fi──▶ KICKR Core 2
Zwift Click ───BLE──▶  Ratas            gear ratio, grade, target power
Heart rate ────BLE──▶                 ◀──────────────── power, cadence, speed
```

- **Virtual gears go over Zwift's trainer protocol, not FTMS.** The trainer has a service of Zwift's (`fc82`, or `00000001-19ca-4651-86e5-fa29dcdd09d1` on older hardware) that takes a gear ratio as a number. The trainer then does the rest itself: it knows the real ratio from cadence and flywheel speed and changes the resistance to match. The characteristics and the `RideOn` greeting are the ones the Click pucks use, which `RatasKit` already has. The trainer's messages are not encrypted.
- **One protocol for a whole ride.** A trainer that has been greeted over Zwift's protocol is reported to stop answering FTMS, and one project found its gears stopped working when it sent FTMS grade as well. Zwift's protocol carries all three things the ride needs: gear ratio, grade and target power. So ERG goes over it too, and the app does not switch protocols mid-ride.
- **FTMS is the fallback, for the whole ride.** Target power and grade are standard commands. Gears are then faked, either by a fixed resistance level for each gear, which one project found to feel like a real shift, or by adding to the grade.
- **It may not work.** One project found a JetBlack trainer that acknowledged every Zwift command and changed nothing. Others report it working on a Zwift Hub and a KICKR Core. That is what the bench is for.
- **The ratios come from a real drivetrain.** `src/drivetrain.ts`, `src/gears.ts` and `src/shift.ts` are ported to Swift with shared fixtures. The rider enters `50/34` and `11-34` and shifts through the ratas sequence, or through front and rear separately. This is what no other app has.
- **Grade goes to the trainer scaled.** A difficulty setting scales it, as elsewhere. Downhill the trainer cannot push, so the simulation lets the bike coast.
- **Heart rate comes from a strap or from the trainer.** A strap (here a Garmin HRM-Dual) is read directly over the standard heart rate service. The Core 2 can also pick the strap up itself and pass the heart rate on over its own connection, which the rider chooses as the source instead. Both protocols have a place for it in the ride data. On the Apple TV that frees a Bluetooth place.
- **Without a trainer** a power meter and cadence sensor are enough to ride, with no resistance. A fake trainer driven from the screen or a keyboard is there for the simulator, which has no Bluetooth.

### Gears and ERG

| | Gears | ERG |
| --- | --- | --- |
| The trainer gets | A gear ratio and the grade | A target power |
| Shift up and down | Next and previous gear | Target up and down, 5 W a press, 25 W on a long press |
| Speed in the world | From power, grade, mass and drag | The same |
| Default in | A free ride | A workout |

The mode can be changed at any time in a ride, by a button on the screen or one on a controller. Switching from gears to ERG starts at the current power, rounded to 5 W. A workout ridden in gears shows the target and does not hold it.

## The ride

- **Physics.** Speed comes from power, total mass, grade, rolling resistance and air drag, stepped at a fixed rate. It is plain Swift in `RatasKit` and tested without a device.
- **Screen.** Power, cadence, heart rate, speed, gear or target, grade, distance, time, and the elevation ahead. The drivetrain drawing is on it, turning at the real cadence and shifting with the gears.
- **Free ride.** Pick a route and go. Gears by default.
- **Workout.** Steps of time and power, as a share of FTP. FTP is read from Health. Built-in workouts first, importing `.zwo` files later.
- **Pause.** By button, and by itself when the pedals stop. A sensor that drops comes back by itself and the ride carries on.
- **Bots and ghosts**, off unless chosen. A ghost is one of your own saved rides on the same route, replayed. A bot holds a power or a power-to-weight and goes through the same physics. Drafting can come with them.

## The world

- **RealityKit**, with its own camera and no AR. It is in both SDKs (checked: `RealityKit.framework` is in the tvOS 27.2 SDK), so one renderer serves both devices. SceneKit is deprecated.
- **Low-poly on purpose.** Flat shading, no textures to speak of, instanced trees, fog that hides where the world ends. The budget is 60 frames a second on the iPad mini for two hours without it throttling.
- **Helsinki from open data, built ahead of time.** A script in `scripts/` turns map data into small tiles that ship inside the app, so nothing is downloaded while riding. Roads, water and building footprints from OpenStreetMap, building heights and the ground from the city's and the National Land Survey's open models. Buildings pushed up from their footprints are already the look that is wanted. A few landmarks can be modelled by hand later. The licences ask for attribution and have to be read before the data ships.
- **Routes are lines along real streets and paths**, with the height of each point. A path shared with walkers, or a short stretch of gravel, is a road like any other in the app. Three city loops and three out-of-town loops are built in, see below.
- **GPX.** A track inside the Helsinki tiles is ridden in the city. A track anywhere else gets a generated landscape around it, shaped by its own elevation. On the iPad a file is opened from Files or shared to the app. The Apple TV has no files, so it gets routes from the iPad through iCloud.

### Helsinki: where to start

From a search of what people ride. Strava's own counts sit behind a login and were not read; the evidence is the city's bike counters, rider counts on komoot, club rides and forum threads.

**The first build is the inner west**: Kamppi and Baana, Ruoholahti, Lauttasaari, Kaskisaari, Lehtisaari, Kuusisaari, Munkkiniemi, Meilahti and Seurasaari, Töölö, Hietaniemi. Roughly 60.14 to 60.21 N and 24.83 to 24.95 E, a guess to be drawn properly. It holds the first two loops whole, Baana, and the western half of the third. Going east to about 24.99 takes in all of the third.

| Loop | Length | What it is | Line |
| --- | --- | --- | --- |
| Seurasaarenselkä shore route | 14.4 km, about 80 m up | Ruoholahti, the Lauttasaari bridge, Kaskisaari, Lehtisaari, Kuusisaari, Munkkiniemi, the Meilahti shore past Seurasaari, the Sibelius monument, Hietaniemi | OSM relation 13702695 |
| Around Lauttasaari | 10 km, about 23 m up | The island's shore | OSM relation 7261116, marked as old |
| Inner-city shore route | 15.5 km | Töölönlahti, Hakaniemi, Katajanokka, Kauppatori, Kaivopuisto, Eira, Ruoholahti, Hietaniemi | OSM relation 13702694 |
| Baana | 1.3 km | The old rail cutting from Ruoholahti to Kansalaistori. A link between loops, not a loop | |

The three loops are signed by the city, and the Lauttasaari bridge is the busiest bike counter in Finland, at about a million crossings a year. The lines are in OpenStreetMap as route relations, so the build script can take them from the same data as the streets.

**It is all flat.** The climbing, and what road riders actually train on, is out of town. Three loops there are built in as well, each as a GPX route with a generated landscape along the road instead of modelled tiles:

- **Sipoo, north-east.** The club loops through Immersby, Hindsby and Sotunki, 40 to 63 km with 280 to 390 m of climbing. There are public GPX files for a 50 km club loop and a 40 km Östersundom loop.
- **Bodom, north-west.** Pitäjänmäki, Bemböle, around the lake and back, 49 km with 360 m.
- **Tuusulanjärvi, north.** 55 km with 300 m.
The built-in loops go through the same code as a GPX file the rider brings, so they are its first test. Their tracks are drawn from OpenStreetMap, along the roads the loops are known to follow. The public GPX files that were found are only a reference for which roads those are.

Left for later: Malminkartanonhuippu, the city's highest point at 91 m, for repeats (its paths are gravel), and the 400 m velodrome in Käpylä as a closed circuit.

Sources: [the city's shore routes](https://kaupunkitilaohje.hel.fi/kortti/rantareittien-opastus/), [MyHelsinki's routes](https://www.myhelsinki.fi/visit/things-to-do/7-helsinki-cycling-routes/), [the baana network](https://fi.wikipedia.org/wiki/Helsingin_baanaverkko), [komoot's road routes around Helsinki](https://www.komoot.com/guide/902127/road-cycling-routes-around-helsinki), [Juoksija's Sipoo loop with GPX](https://juoksija.fi/pyorareitit/pyorareitti-helsinki-vantaa-sipoo-kaupungista-maalle-ja-takaisin/), [the Östersundom loop](https://jalki.fi/routes/179-ostikasta-ostikaan-nelkyt-kilsaa-landea), [the Bodom loop](https://www.komoot.com/smarttour/31221352).

## Apple's own features

What each one is for, and where it is. Availability was checked against the Xcode 27.2 SDKs.

| Feature | iPad | Apple TV | Use |
| --- | --- | --- | --- |
| HealthKit workout | yes | no | The ride record |
| RealityKit | yes | yes | The world |
| Picture in picture | yes | yes | A film or a show over the ride |
| Audio session hints | yes | yes | Silence when another app plays |
| CloudKit | yes | yes | Routes, settings and rides between the two |
| SwiftData | yes | yes | Rides and routes on the device |
| Live Activity | yes | no | The ride on the lock screen and beside other apps |
| WorkoutKit | yes | no | Possibly the workout format |
| Game controllers | yes | yes | Menus by remote or controller |

### Health

- **On the iPad** a ride is a workout session with a live builder (`HKWorkoutSession` and `HKLiveWorkoutBuilder`, which reached iPadOS in 26.0). It is indoor cycling with power, cadence, speed, distance, heart rate and energy as samples, so it appears in Fitness like a ride from a watch.
- **Read from Health:** weight for the physics, FTP for workouts.
- **The Apple TV has no HealthKit.** A ride there is kept as a file and sent to the app's iCloud container. The iPad or iPhone app writes it to Health the next time it is opened. This is the one place that needs the network, and only after the ride. tvOS also gives an app no storage it may keep, so iCloud is where the Apple TV's rides have to live anyway.
- **A file to take elsewhere** (FIT, through the share sheet) can come later. Nothing is uploaded by the app.

### Picture in picture

There are three ways to watch something while riding, and they need different things.

1. **The video app's picture over Ratas.** Start the film, send it to picture in picture, open Ratas. This works on both devices with nothing built, as long as the video app supports it. Ratas only has to keep its numbers out from under the picture, or let them be moved.
2. **Ratas beside the video app**, in two windows on the iPad. Ratas has to keep the ride going while it is not the window in use.
3. **Ratas as the small picture.** The video app has the whole screen and Ratas floats over it as a strip of numbers: power, target or gear, time, the current step. The world is not drawn, and the ride keeps running. This needs the picture-in-picture background mode next to the Bluetooth one the app already has. On a screen as small as the mini's it is probably the one that gets used. It cannot be done on the Apple TV, where an app that is not in front does not run.

The first is free and comes first. The third is worth building once ERG and workouts exist, because that is when one watches a film.

### Sound

Ratas uses the ambient audio session, which plays alongside other apps and obeys the mute switch. Its own sounds (a shift, a step starting, a finish) count as secondary: the system says when another app is playing (`secondaryAudioShouldBeSilencedHint` and its notification), and Ratas then plays nothing. It never turns another app's sound down.

## Apple TV

- **Two Bluetooth sensors at a time.** Every Apple TV 4K so far has had this limit, the 2026 one included. A Di2 and two pucks and a trainer and a heart rate strap is five.
- **So the trainer goes over Wi-Fi there.** The Core 2 has Wi-Fi and reviews report that apps on the same network get data and control over it. That leaves Bluetooth for the Di2 and one more: a heart rate strap, or one puck if the heart rate comes through the trainer. Whether the gear ratio command works over Wi-Fi is open.
- **Both pucks do not fit** next to a Di2, unless the trainer can pass them on as well.
- **Menus by the remote.** The screens are the same SwiftUI with a layout for ten feet away and the focus engine.
- **No files, no Health, no storage of its own.** See above: all three go through iCloud and the iPad.
- **Only in front.** The decision in the bridge plan against tvOS was about running behind MyWhoosh. Here Ratas is the app in front, so it does not apply.

## Controls

The press mapping from the bridge stays. What changes is the target: a press maps to an action in Ratas instead of an OpenBikeControl button.

- Shift up and down, which in ERG change the target
- Front shift up and down, when not riding the sequence
- Gears or ERG
- Pause
- Camera
- Menu, select and back

## Layout

| Path | What |
| --- | --- |
| `apple/RatasKit` | Pure Swift, no Bluetooth and no screen: gearing, physics, trainer messages (FTMS and Zwift), routes, workouts, the ride record, and what is there now |
| `apple/Ratas` | The app: Bluetooth and Wi-Fi links (`TrainerCentral`, and `TrainerSpike` for the bench), the ride that joins them, the RealityKit world, the screens, Health |
| `scripts/` | The Helsinki build, next to the spike |
| `fixtures/` | Test data shared by Bun and Swift, as now |

The ride is a loop with a fixed step that takes sensor readings and presses in, and gives a state out. The world and the screen only read the state. That keeps the ride testable and lets it run with nothing drawn, which picture in picture needs.

## Order of work

Each step ends in something that can be ridden or looked at.

1. **Project for both devices.** Done, see *State*.
2. **Trainer spike.** Connect to the Core 2 from the iPad, read power, cadence and the bridged heart rate, set a target power, set a gear ratio. This settles the biggest unknown before anything is built on it.
3. **Gearing and physics in `RatasKit`**, with the fake trainer.
4. **A straight road** in RealityKit with the numbers on it, on both devices. This settles the frame rate.
5. **A free ride on the real trainer**, in gears and in ERG, with the controllers.
6. **Health** on the iPad.
7. **Helsinki**: the build script, the inner west, the Seurasaarenselkä loop first.
8. **Workouts.**
9. **Ratas as the small picture.**
10. **Apple TV for real**: Wi-Fi trainer, the layout, rides through iCloud.
11. **GPX and the generated landscape**, with the Sipoo, Bodom and Tuusulanjärvi loops built in.
12. **Ghosts and bots.**

## State

- [x] **The project builds for iPhone, iPad and Apple TV.** One target, deployment target 26.0. The bridge screen is still the whole app. It compiles for tvOS and has not been run there.
- [x] **Trainer messages in `RatasKit`**, tested: gear ratio, grade and target power for both protocols, and the ride data of both.
- [x] **Trainer bench written.** A screen behind *Trainer bench* that finds a trainer, shows what it says three ways (FTMS, Zwift, heart rate service) and sends each command from a button. It builds and has not been run.
- [x] **The same bench on the web page**, as its last section, for Chrome on a computer. `src/trainer.ts` has the messages and both sides are tested against `fixtures/trainer.json`. It can only reach the services it asks for (FTMS, Zwift's, heart rate), so its list of what the trainer offers is shorter than the app's.
- [ ] **Bench run on the Core 2**, from either. See below.
- [ ] Everything else.

```
swift test --package-path apple/RatasKit
xcodebuild -project apple/Ratas.xcodeproj -scheme Ratas -destination 'generic/platform=iOS' \
  -derivedDataPath apple/.build/xcode CODE_SIGNING_ALLOWED=NO build
xcodebuild -project apple/Ratas.xcodeproj -scheme Ratas -destination 'generic/platform=tvOS' \
  -derivedDataPath apple/.build/xcode CODE_SIGNING_ALLOWED=NO build
```

### On the bench

In the app, or with `bun run web` in Chrome on the Mac. With Zwift, MyWhoosh and the Wahoo app closed, and the heart rate strap on and paired to the trainer. Share the log afterwards: it has every byte in both directions and the list of what the trainer offers.

1. **Find and connect.** The log lists the services. Is there `1826`, `FC82`, `180D`?
2. **Pedal.** Which of the three rows fill in, and which carries the heart rate?
3. **FTMS:** *Take control*, *Start*, *Hold the power* at 150 W, then 200 W. Does the resistance follow? Then *Set the grade* at 0 and at 5.
4. **Zwift:** *Greet*. Does the log show it coming back? If not, the other greeting.
5. **Set the gear ratio** at 2.4, then 3.4, then 1.6, pedalling steadily. Does it feel like a shift, and how fast?
6. **Zwift:** *Hold the power* and *Set the grade*.
7. **FTMS again**, without reconnecting. Does *Take control* still get an answer?
8. **Disconnect and connect again**, and FTMS once more.

## Open questions

- **Does the Core 2 act on the gear ratio command from an app that is not Zwift?** Other projects say so for the KICKR Core. Their firmware number, 1.3.17, is the first KICKR Core's; the Core 2 counts its own (3.5.4 here).
- **Which greeting?** `RideOn` alone, or with `02 01` after it, and is the `41 08 05` one project sends needed?
- **Does the greeting really switch FTMS off**, and until when?
- **A patent.** US 11,986,700, *Virtual shifting for exercise devices*, is named by one project as something to read before giving an app with virtual gears to others. It has not been read here.
- **Does Wi-Fi carry the Zwift protocol**, or only FTMS? If only FTMS, the Apple TV gets faked gears or the trainer takes one of its two Bluetooth places.
- **How does the trainer pass the heart rate on?** As a heart rate service of its own, or inside the ride data. And does it pass on the pucks?
- **The left puck's lock.** It still needs Zwift about once a day. With the Di2 as the main control this matters less.
- **Heart rate from an Apple Watch.** There is no plain way to read it live on an iPad, so it is left out.
- **How big the tiles get**, and whether the whole city fits in the app or districts are fetched once and kept.
- **Is WorkoutKit's workout format a fit** for power steps, or is a small format of our own simpler?

## Sources

- Zwift trainer protocol: [the messages, as kept by incyclist](https://github.com/incyclist/devices/blob/main/protos/zwift_hub.proto), [qdomyos-zwift](https://github.com/cagnulein/qdomyos-zwift), [MaximumTrainer's findings](https://github.com/MaximumTrainer/MaximumTrainer_Redux/blob/master/notes/zwift-cog-protocol-findings.md), [my_ride_control, issue 7](https://github.com/Alexey-Stp/my_ride_control/issues/7), [zwift-ride-shifter-controller](https://github.com/richenip/zwift-ride-shifter-controller), [RideBridge](https://github.com/paulwongkwan/RideBridge), [vshift](https://github.com/greatericontop2/vshift), [Makinolo on the Zwift Play](https://www.makinolo.com/blog/2023/10/08/connecting-to-zwift-play-controllers/)
- Faked gears over grade: [zwift-virtual-shifting-mobile](https://github.com/dadepro/zwift-virtual-shifting-mobile)
- KICKR Core 2: [DC Rainmaker's review](https://www.dcrainmaker.com/2025/11/wahoo-kickr-core-2-in-depth-review.html), [Cycling Weekly's review](https://www.cyclingweekly.com/reviews/turbo-trainers-indoor-training/wahoo-kickr-core-2-with-zwift-cog-and-click-review-zwift-ready-smart-trainer-with-premium-features)
- Apple TV's two sensors: [Wahoo support](https://support.wahoofitness.com/hc/en-us/articles/360001014839-Using-a-Wahoo-Smart-Trainer-with-an-App-on-Apple-TV), [the5krunner on the 2026 Apple TV](https://the5krunner.com/2026/11/13/apple-tv-4k-zwift-initial-sports-review/)
