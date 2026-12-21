# Cycling app

Ratas becomes its own indoor cycling app for iPad and Apple TV: it drives the trainer, simulates the ride, draws a world of voxels and takes the Di2 shifters and Zwift Click as its controls. The [MyWhoosh bridge](mywhoosh-bridge.md) stays in the app as a mode until this replaces it.

This is a design in progress. It says what has been decided, what was checked and how, and what is still open. How the app should look is drawn on a canvas, and [The look](#the-look) is that canvas in words and numbers: the target the app's visuals are built towards.

## Decisions

- **One app, same repo.** The Xcode project in `apple/` is reworked in place. One target builds for iPhone, iPad and Apple TV.
- **iPad first, Apple TV second.** The devices to hold up on are an iPad mini 6 (iPadOS 26.5) and an Apple TV 4K with Ethernet (tvOS 27.2), which is the third generation or later and so has at least the mini's chip. The deployment target is 26.0 on both.
- **Solo and offline.** No accounts, no servers, no other riders. Nothing in a ride needs the network. Bots and ghosts are an option, and they run on the device.
- **Helsinki is the built-in world.** A GPX file can be ridden as well.
- **Voxels.** The world and the rider are made of cubes, and the panels over them are cut and stacked in blocks to match. What that looks like is drawn on the *Voxel ride trainer UI* canvas, and [The look](#the-look) keeps this document in step with it.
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
- **Screen.** Power, cadence, heart rate, speed, gear or target, grade, distance, time, and the elevation ahead. The drivetrain drawing is on it, turning at the real cadence and shifting with the gears. [The look](#the-look) has the panels these go in, and says which of them are not drawn yet.
- **Free ride.** Pick a route and go. Gears by default.
- **Workout.** Steps of time and power, as a share of FTP. FTP is read from Health. Built-in workouts first, importing `.zwo` files later.
- **Pause.** By button, and by itself when the pedals stop. A sensor that drops comes back by itself and the ride carries on.
- **Bots and ghosts**, off unless chosen. A ghost is one of your own saved rides on the same route, replayed. A bot holds a power or a power-to-weight and goes through the same physics. Drafting can come with them.

## The world

- **RealityKit**, with its own camera and no AR. It is in both SDKs (checked: `RealityKit.framework` is in the tvOS 27.2 SDK), so one renderer serves both devices. SceneKit is deprecated.
- **Voxels on purpose.** Everything is cubes on a grid: the ground, the road, the trees, the houses, the rider and the bike. A cube has one flat colour and no texture, the trees are instanced, and fog hides where the world ends. [The look](#the-look) has the sizes, the colours and the light. The budget is 60 frames a second on the iPad mini for two hours without it throttling.
- **Helsinki from open data, built ahead of time.** A script in `scripts/` turns map data into small tiles that ship inside the app, so nothing is downloaded while riding. Roads, water and building footprints from OpenStreetMap, building heights and the ground from the city's and the National Land Survey's open models. Buildings pushed up from their footprints and cut to the cube grid are already the look that is wanted. A few landmarks can be modelled by hand later, as voxel models. The licences ask for attribution and have to be read before the data ships.
- **Routes are lines along real streets and paths**, with the height of each point. A path shared with walkers, or a short stretch of gravel, is a road like any other in the app. Three city loops and three out-of-town loops are built in, see below.
- **GPX.** A track inside the Helsinki tiles is ridden in the city. A track anywhere else gets a generated landscape around it, shaped by its own elevation. The canvas's worlds are such a landscape: a road with generated ground, trees, rocks and houses along it and mountains behind. On the iPad a file is opened from Files or shared to the app. The Apple TV has no files, so it gets routes from the iPad through iCloud.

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

## The look

How the app should look is drawn first and written down second. The drawing is a design canvas, **[Voxel ride trainer UI](https://claude.ai/code/artifact/c0a34139-9bf7-43aa-913c-a5124414172d)**: six screens that run in a browser. On the four ride screens a voxel world moves behind the numbers. The ride picker and the summary have a still of it. The canvas is the target for everything that is seen. Only its owner can open it, so this section is the canvas in words and numbers, enough to build towards and to check against.

The two are kept in step like this:

- **The look changes on the canvas first.** A colour, a size or a layout is changed there, then here, then in the app. Taste is never decided in code. What a device cannot draw, or cannot hold at 60 frames a second, is found in the app. It is then written under the open questions, and the canvas and this section are changed to what the device can do.
- **This section says when it was read.** Last on 20 December 2026, at canvas version `1797733769-d99f`. If the canvas has moved on, this section is behind, and it is brought up to date before more of the look is built.
- **A screen is done when it matches.** The app is put beside the artboard at the artboard's size: the Apple TV at 1920 by 1080, and the iPad in the simulator of a 12.9-inch iPad until there is an artboard for the mini. Layout, sizes, colours and type have to match. The rides, places and numbers do not. Its row in the table below then says yes.
- **A screen is drawn before it is built.** What has no artboard has no target, and gets one first.
- **The canvas's content is made up.** Its rides, places and numbers fill the screens and decide nothing. The rest of this document says what the app does. Where the canvas pulls another way is listed under [Questions about the look](#questions-about-the-look) until it is settled on one side.

### Screens

| Artboard | Size | The target for | Built |
| --- | --- | --- | --- |
| Apple TV: threshold interval | 1920 × 1080 | A workout ride: steady steps held at a target | no |
| Apple TV: sprint | 1920 × 1080 | A step ridden all out: one number and a tower | no |
| Apple TV: mountain climb | 1920 × 1080 | A climb: the gradient leads and the profile is by kilometre | no |
| iPad: ride with touch controls | 1366 × 1024 | The workout ride with its buttons, and the paused ride | no |
| Apple TV: pick a ride | 1920 × 1080 | Choosing a ride with the remote | no |
| iPad: ride summary | 1366 × 1024 | After the ride | no |

Not drawn, so with no target yet:

- A free ride in gears, with the gear, the drivetrain drawing and the button between gears and ERG.
- The sprint and the climb on the iPad, the ride picker on the iPad and the summary on the Apple TV.
- A city: a street between buildings, a junction, a bridge, the sea shore. That is most of Helsinki.
- Finding sensors, settings, the bridge, the small picture, the Live Activity, and anything on an iPhone.

### How the world looks

- **Cubes on a grid.** Half a metre beside the road, out to 16 m on either side, and one metre beyond that. Mountains are 9 m cubes and clouds 5 m. The rider and the bike are 3 cm cubes.
- **A cube is one colour.** There are no textures. Neighbouring cubes differ by a few per cent, the corners where cubes meet are darker, and the edges of each cube catch the light a little, so that a wall reads as blocks and not as one flat face.
- **Light.** One sun with soft shadows, light from the sky above and from the ground below, a white fill at strength 0.7 from behind the camera, and the ACES filmic tone curve. The sky is a gradient of three colours: the lowest at the horizon, the middle one by 10° up and the top one by 30°, all drawn 16% darker. Fog thickens with the square of the distance and hides where the world ends, and the mountains and clouds stand beyond it. The colours below go in before the light and the tone curve, so a still does not show them as they are written.
- **The road** is 7 m wide, in three close greys. The dashed centre line (3 m on, 5 m off) is 1 m wide, and the outer half metre of the road on each side is an edge line. The ground is flat to 4.5 m from the centre line. The land rises on the left and falls to water on the right.
- **Beside the road.** A low stone wall runs along the left and a white post-and-rail fence along the right, each 5.5 to 6.5 m from the centre line. The wall is 1 m high and drops to half a metre for about one metre in four. The fence has a post 1.5 m high every 5 m and one rail between half a metre and a metre up. Pines are 6 to 13 m tall and leafy trees 5 to 8.5 m. About three trees in four stand on the left, and a row of them stands 8 to 11 m left of the centre line. Rocks are 1.5 to 4 m across and sit a little into the ground. Flowers are single half-metre cubes on the grass, with single cubes of longer grass among them. A house is 6 by 8 m, with walls 5 m high under a pitched roof. There are four, and none in Alpine.
- **The road is straight.** The canvas's world is one straight road, 384 m long and repeated. A bend or a climb is made by bending the picture with distance: a point d metres ahead is moved sideways by the bend times d squared, and up by the hill times d squared over d + 30. The bend is 0.00035 on the threshold artboard, −0.0003 on the sprint and −0.0005 on the climb, where the hill is 0.16. On the iPad the bend swings up to 0.00042 either way. Mountains and clouds are not bent. The rider does not steer and does not pitch up a hill. The rider does rock from side to side with each turn of the pedals, by 0.8° seated and 2.9° out of the saddle, and the bike leans the other way under the rider.
- **The zone is in the world.** Kerb blocks line both edges of the road, 3.75 m from the centre line. Each is a metre long, half a metre wide and stands 32 cm above the road, with a metre between them. They are by turns off-white and the colour of the current power zone. The coloured ones glow, with 45% of their own colour. An arch over the road stands where the next step begins: two posts 1 m square and 7 m high, 9 m apart, with a beam 1.5 m deep across the top. It is drawn from 330 m away. The arch, and the kerb beyond it, are already in the next step's colour, so riding through it changes the colour of the kerb around the rider. The road stays grey.
- **The rider is seen from behind**: from 1.2 m to the right, 2.15 m up and 4.9 m back, looking at a point 1.35 m to the rider's left and 6 m ahead. The point is 0.3 m above the road on the threshold artboard, 0.35 m on the sprint and 0.15 m below the road on the climb. The field of view is 48° from top to bottom, which is 77° across on a television. In a bend the camera leans by 40 times the bend, about 1°.
- **The rider.** The legs turn at the cadence and the wheels at the speed. There are three poses: seated, out of the saddle on a climb, and sprinting. The rider is in orange and navy and a pacer in teal.
- **Two screens look from elsewhere.** The ride picker shows the rider from behind, higher up and from the left. The summary shows the rider from the left side, at the height of the wheels, with the fence and the mountains behind. Both are stills on the canvas, so there are no camera numbers for them yet.
- **Speed is felt.** The roadside blurs along the direction of travel, more the faster it goes, as through a shutter open for 0.03 s. The riders stay sharp. From 28 km/h, and in full at 60, the view widens by up to 11°, the camera moves in by up to 0.55 m and trembles by up to 1.2 cm, and the white streaks that pass grow in number, to 90, and in brightness. From 44 km/h blocks of dust in the world's sand colour fly off the rear wheel, up to 70 of them. The corners of the picture are a quarter darker at any speed.
- **Three views** on the iPad, changed by a button: close, low and high. The camera glides from one to the next. The iPad starts in the close one, which is nearly the view above from a little further back.

| View | Right | Up | Back | Looks at: left, up, ahead | Field of view |
| --- | --- | --- | --- | --- | --- |
| Close | 1.2 | 2.15 | 5.6 | 1.35, 0.2, 6 | 50° |
| Low | 1.5 | 0.95 | 4.3 | 1.5, 0.35, 6 | 54° |
| High | 3.2 | 5.2 | 9.5 | 1.2, 2.2 below the road, 8 | 48° |

The canvas has three worlds. Each is a palette, a light and a shape of land.

| | Lake | Dusk | Alpine |
| --- | --- | --- | --- |
| Sky, from the top down | `#1668b8` `#4fb0dd` `#b5e0e6` | `#3b3a78` `#d96f7c` `#ffc27a` | `#1753a6` `#5a9cd6` `#c3d9e8` |
| Fog | `#9fcfdc`, density 0.0036 | `#f0a07c`, 0.0052 | `#a9c3dc`, 0.0034 |
| Sun | `#fff0cf`, strength 3.3, 37° up, from behind on the left | `#ffb56b`, 4.2, 23° up, from ahead on the left | `#fff2dc`, 3.5, 45° up, from behind on the left |
| Sky light, ground light | `#bfe3ff`, `#6f8f5a`, strength 1.55 | `#cdb4f0`, `#a0708a`, 2.7 | `#cfe2ff`, `#8a8f98`, 1.5 |
| Exposure | 1.0 | 1.02 | 0.98 |
| Grass | `#6fb03c` `#82bf45` `#5d9f3a` | `#7d8a3c` `#94933f` `#6a7a3d` | `#9aa653` `#aab15c` `#87964c` |
| Road | `#4a5563` `#515c6a` `#454f5d` | `#4b4560` `#534c68` `#443f58` | `#545b66` `#5c636e` `#4d545f` |
| Pines | `#23694d` `#2e7d55` `#1c5a46` | `#2d4a55` `#365a5c` `#274050` | `#1f5548` `#2a6653` `#184840` |
| Leaves | `#93c23f` `#b4cf4a` `#78ad3a` | `#e07b3a` `#f09b3e` `#c95f3c` | `#e3a534` `#eebb44` `#cf8c2e` |
| Trunks, of pines | `#6d4a33` | `#5a3a38` | `#5f4636` |
| Rock | `#9ba3a3` `#848e92` | `#8d7f92` `#74687f` | `#a7a5a4` `#8c8d93` |
| Earth, sand | `#9a7448`, `#e6cf98` | `#8a5a44`, `#e0a877` | `#8b7560`, `#b7ab94` |
| Flowers | `#ffd84a` `#ffffff` `#ff8fa3` | `#ffd27a` `#ffb0a0` `#fff0d0` | `#ffffff` `#c9b3ff` `#ffe27a` |
| Water | `#1d9bb0` | `#8a5f95` | `#4e8fb0` |
| Mountains | `#3f7088` `#346078`, mixed 30% towards the fog | `#7a5788` `#694c7c`, 40% | `#556d8e` `#475f80`, 22% |
| Land | Rises about 9 m on the left by 46 m from the centre line, falls about 7 m on the right to water 5.6 m below the road, with sand at the shore | The same, rising about 7 m | Rises about 21 m by 24 m from the centre line, in places as a rock wall, and falls about 15 m to water 15 m below the road. Snow above 15 to 25 m, more pines and boulders, no houses |

- **Mountains** are not fogged. Their colours are mixed towards the fog colour instead, by the share in the table. In all three worlds a mountain has three bands: its foot in the world's first two pine colours, then the two mountain colours, then a cap of snow, `#f4f8fc`.
- **The dusk sun** is also seen: a square with a glow, low in the sky ahead and a little to the left.
- **Leafy trees have birch trunks**: `#e8e6df` with about one cube in four in the world's trunk colour, and none of those in Alpine.
- **Water is not cubes.** It is a flat sheet marked into 1 m squares, each a little lighter or darker than the next, with a slow wave of light across them. Far away it fades towards the middle sky colour.
- **Clouds** are white and glow a little in the lowest sky colour.

The same in all three: road lines `#f4f1e6`, the white kerb block `#fbf7ea`, the fence `#f5f1e8`, the wall `#b9b3a6`, snow on the ground `#f7fbff`, and houses with `#f3e8d2` walls, `#c4523c` roofs and `#ffd98a` windows. The rider's kit is `#ff5a2e`, `#fff4dd` and `#17304a`, with a `#fff8ec` helmet and a navy frame. The pacer's is `#2fc4c9` and `#0f4f66`, on a `#f2f5f4` frame. A second pacer, in the ride picker's lake picture, is in yellow `#f2c22f` and purple `#3b2f63`. Every rider has `#1c2430` shorts, `#f6f5ef` shoes and socks, `#15191f` tyres and a red rear light, `#ff2a2a`.

### The panels

The numbers sit in panels over the world, along its edges, so that the rider and the road ahead stay clear.

- **Stepped corners.** A panel is a rectangle whose corners are cut in two steps of 7. A button or a chip has one step of 5. Nothing is rounded, and there are no borders and no shadows.
- **Dark, mostly.** A panel is the ground colour at 90%, so the world shows through a little. The bar along the bottom of the climb and of the iPad ride is at 92%, and the summary's panel at 93%.
- **One number leads a panel.** Its label is above it in the quieter colour, its unit after it in the quieter colour, and one line of context below.
- **Colour comes from the zones.** Panels are dark, white and grey-blue. Every other colour on them is one of the zone colours, except the pacer's label. Mostly it is the power zone. The same colours also grade other things from easy to hard: how steep a kilometre is, and how high the sprint tower is lit. Green also marks a sensor that is connected.
- **What matters most is turned white**, with dark text: the gradient on a climb, the ride in focus, the *Paused* notice, the main button.
- **Bars are stacked blocks** with gaps between them, never a smooth shape. The big blocks, those of the gauge and the tower, have a lighter top edge whether lit or not: white at 28 to 30%, 5 high on the Apple TV's gauge, 4 on the iPad's and 7 on the tower. The small blocks of the workout bar, the climb profile and the minute chart are flat.
- **Words.** Saira at weight 600. Names, headlines, zone chips, the main button and the small figures are Saira at 700, and the lines about a ride in the picker at 500. The big numbers are Saira Semi Condensed at 700. Digits all have the same width, so a number that changes does not move.

| Colour | | Used for |
| --- | --- | --- |
| Ground | `#0e1824` | Behind everything, the fill of a panel at 90%, and text on white |
| Text | `#ffffff` | Numbers and words. Also the main button, the panel that leads, and the mark on *now* in a bar |
| Quiet text | `#d3dee8` | Labels, units and second lines. On white it is `#43566a` |
| Button | `#2b3d52` | A button that is not the main one |
| Card | `#16263a` | A ride that is not in focus, *Discard* |
| Rule | `#34475c` | Lines between table rows |
| Unlit | white at 16% | A block of a gauge that is not lit |
| Dusk panel | `#141022` at 90%, quiet text `#ded6ea` | Panels over the dusk world |
| Ridden | `#a9b8c6` | The gradient figures of kilometres already climbed |
| Pacer label | `#0f4f66` | The label over a pacer |
| Focus | `#ffffff`, 4 wide, 4 away | The ring the canvas gives what the remote or keyboard is on. The stepped corners cut it off, so no artboard shows it. On the picker, focus is the taller white card |

| Zone | Colour | On the canvas |
| --- | --- | --- |
| 1 | `#6fb7ff` | Under 56% of FTP: recovery, cool-down |
| 2 | `#5fd39a` | Under 90%: warm-up |
| 3 | none | |
| 4 | `#ffc53d` | Up to 105%: threshold |
| 5 | `#ff9838` | Above 105% |
| All out | `#ff6b61` | A sprint |

Sizes are in points, on the artboards of the workout ride. The climb uses the same for its panels, and has its own for its bar, in its paragraph below. The sprint is larger throughout and has its sizes in its paragraph below.

| | Apple TV | iPad |
| --- | --- | --- |
| Margin | 80 at the sides, 60 above and below | 32 |
| Panel | 400 wide, 26 to 32 of padding, 24 apart | 296 wide, 18 to 24 of padding, 16 apart |
| Label | 30 | 20 |
| Power | 166 | 124 |
| Time left | 160 | 112 |
| Speed | 112 | 80 |
| Heart rate, cadence | 92 | 66 |
| Unit after the power | 44 | 30 |
| Unit after the speed | 34 | 24 |
| Zone chip | 26 | 18 |
| Second line | 28 to 30 | 19 to 20 |
| Gauge block | 34 high, 4 apart | 24 high, 3 apart |
| Target frame | 4 thick | 3 thick |
| Workout bar | 124 high. Blocks 9 high and 2 apart, columns 4 apart | Blocks 8 high and 2 apart, columns 3 apart |
| Workout name, line under it | 32, 28 | 24, 20 |
| Pacer label | 26 | |
| Button | | 64 high and 12 apart, text at 22, the main one at 24 |

### On each screen

A number after *at* is the size of the type.

**A workout ride.** Power and speed are on the left, the step and the body on the right, and the workout along the bottom.

- *Power*: the zone as a chip, the watts, and a gauge of 20 blocks of 20 W, lit in the zone's colour up to the power. A white frame 40 W wide marks the target on the gauge. Below are the target in watts and a cue such as *On target*, in the zone's colour.
- *Speed*, with the grade under it on the Apple TV.
- *The step*: its name, the time left, and what comes next with its colour and its power. The Apple TV also gives the next step's length, on a second line.
- *Heart rate and cadence*, side by side, with bpm and rpm under them on the Apple TV.
- *The workout*: its name, the time ridden of the whole, a column of blocks for every minute, the distance, and on the Apple TV the energy. A column is in its zone's colour and is taller the harder the minute: on the canvas 3 blocks for recovery, 8 for threshold (7 on the iPad), a warm-up that rises from 2 to 5 and a cool-down that falls from 4 to 2. Minutes still to come are at 42% and the current one is white.
- *A pacer*, on the Apple TV artboard only, has a small label over it with its distance ahead.
- *On the iPad* a row of buttons sits under the workout, in the same panel: intensity down and up in steps of 5% between 70 and 130, with the intensity between them as a number at 30 over the word *Intensity*; hide the numbers; change the view; skip the step; and pause, which is the white one. Intensity scales the target of every step, so the zone, its colour and the next step's watts change with it. The hide button reads *Hide stats* or *Show stats*, the view button the name of the view, and the pause button *Pause* or *Resume*. Skipping does nothing on the last step. Hiding the numbers leaves the world, the workout, the buttons and the *Paused* notice.
- *Paused*: a white notice at the top, 400 wide and centred, says so at 44 and how to go on at 20. Power, speed and cadence read 0, the cue reads *Paused*, the clock stops and the world stands still.

**A sprint.** One panel down the whole left side, 480 wide with 36 of padding, holds the power at 204 with its W at 48, and a tower of 14 blocks of 50 W, each 200 wide and 6 apart in a height of 600: green to 250 W, yellow to 400, orange to 550 and red above. Unlit blocks are white at 14%. Two white lines, 224 wide and 5 thick, mark today's best and the power to stay above, each with its watts at 34 and its name at 28 beside it, 12 to the right of the line. A line's middle is at its power's share of 700 W up the tower. A block lights when the power passes its middle, so 626 W lights 13. Labels are at 34 and the chip at 28. The chip says *All out*, in `#1b0d14` on the red. On the right a panel 420 wide says which sprint this is, as *Sprint 4 of 6*, with the seconds left at 228 and *seconds to go* under them at 30, in white. At the bottom right a panel 560 wide has the speed at 186, its unit at 44, with how much the sprint has added to it on the label's row, at the right and in white. The two panels on the right have 32 of padding above and 36 at the sides and below. There is no gauge, target, heart rate, cadence or workout bar.

**A climb.** Power and the body are on the left, the gradient and speed on the right: speed and the body change sides. The gradient takes the place of the step, in a white panel at 172 with its % at 56, and the steepest kilometre still ahead under it, with how far off it begins. Speed has the rate of climbing under it. Heart rate and cadence have no unit under them. The bar along the bottom, 160 high, is the climb. On its left, 324 wide, are its name at 34, the distance left at 30, and the height left with a time at 28 in the quieter colour. Then, 44 further on, for each kilometre its gradient at 26 over six rising columns of blocks, 6 high and 2 apart, in a height of 132, with kilometres 5 apart and columns 4: green under 6.2%, yellow under 7.6%, orange under 9% and red above. What has been ridden loses its colour: its columns are white at 30%, and the figure of a kilometre that is wholly behind is `#a9b8c6`. The current column is white.

**Choosing a ride.** The whole screen is a still of the world of the ride in focus, and changes with the focus. A panel at the top left, 800 by 548, has its name at 72, two lines about it, its workout as blocks, a white *Start ride* button and three facts. A strip at the top right says which sensors are connected. Along the bottom are the rides, each a picture over a name and a line. The one in focus is taller, 352 against 304, and white. The panel has 44 to 48 of padding. The lines about the ride are at 32, *Start ride* and the facts at 34, the facts' names at 26 and the sensor strip at 28. The cards are 28 apart, with the name at 32 and the line at 26.

**After the ride.** A still of the world fills the screen and a panel 672 wide down the right has the result. A headline says how it went. Under it are eight figures in four columns, the power of each minute as blocks with a white mark at the target, a table of the efforts (the three threshold steps, not the warm-up, the recoveries or the cool-down) with target, power, heart rate and cadence, and the time in each zone as one bar divided in proportion, each part naming its zone and its minutes. *Save ride*, in white, and *Discard* are at the bottom left. The panel has 36 to 40 of padding. The headline is at 46 with a line at 22 under it, the figures at 44 with labels at 18 and units at 20, the table at 22 with headings at 18 and rules 2 thick, and the zone bar 52 high with dark text at 20. The minute chart is 156 high, its blocks 6 high and 2 apart, its target mark 3 thick.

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
- **Menus by the remote.** The screens are the same SwiftUI with a layout for ten feet away and the focus engine. Four of the canvas's six screens are that layout, see [The look](#the-look).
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
4. **A straight voxel road** in RealityKit, in the lake's colours, with the rider on it and the power and speed panels over it, on both devices. This settles the frame rate, and whether RealityKit can draw [the look](#the-look) at all.
5. **A free ride on the real trainer**, in gears and in ERG, with the controllers. Its screen and the iPad's ride picker are drawn on the canvas first.
6. **Health** on the iPad, with the summary screen.
7. **Helsinki**: the build script, the inner west, the Seurasaarenselkä loop first.
8. **Workouts**, with the step panel, the workout bar, the arches and kerb colours in the road, and the sprint layout.
9. **Ratas as the small picture.**
10. **Apple TV for real**: Wi-Fi trainer, the four Apple TV screens, rides through iCloud.
11. **GPX and the generated landscape**, with the Sipoo, Bodom and Tuusulanjärvi loops built in, and the climb layout.
12. **Ghosts and bots.**

## State

- [x] **The project builds for iPhone, iPad and Apple TV.** One target, deployment target 26.0. The bridge screen is still the whole app. It compiles for tvOS and has not been run there.
- [x] **Trainer messages in `RatasKit`**, tested: gear ratio, grade and target power for both protocols, and the ride data of both.
- [x] **Trainer bench written.** A screen behind *Trainer bench* that finds a trainer, shows what it says three ways (FTMS, Zwift, heart rate service) and sends each command from a button. It builds and has not been run.
- [x] **The same bench on the web page**, as its last section, for Chrome on a computer. `src/trainer.ts` has the messages and both sides are tested against `fixtures/trainer.json`. It can only reach the services it asks for (FTMS, Zwift's, heart rate), so its list of what the trainer offers is shorter than the app's.
- [ ] **Bench run on the Core 2**, from either. See below.
- [ ] **The look.** Drawn on the canvas for six screens and written down in [The look](#the-look). The table there is filled in screen by screen.
- [x] **The look's numbers in `RatasKit`**, tested: the voxel mesher, the panels' colours, corners and sizes, the zones, the cameras, and what each panel of a workout ride says.
- [x] **The workout ride's panels written**, for the Apple TV and the iPad, behind *Ride screen*, with a demo ride on them. They were written without Xcode: they have not been built, and not been put beside the artboards.
- [x] **The canvas's world and rider in `RatasKit`**, tested against the canvas's own engine run under Node: the land of the three worlds cube for cube, the mountains, the clouds, the water, the arch, the kerb, the rider's cubes, kits, poses and motion. The numbers the tests hold to are in `fixtures/world.json` and `fixtures/rider.json`.
- [x] **The world as a renderer is handed it**, tested: each thing as a mesh with a small picture of its colours, already lit and through the tone curve, and the canvas's frame loop as `WorldMotion`. `voxel-still` draws a picture from them on any computer, without a graphics card. Beside the lake artboard it shows the same road, trees, kerb and riders, without what is listed next.
- [x] **The world drawn behind the panels**, written for RealityKit from those pieces. A first slice: the road is straight, and there is no fog, no rounded edges on the cubes, no shine of the sun off a surface and no sun in the sky. Like the panels, it has not been built. The panels and this view were read through once more against Apple's documentation, and what that found is mended. What only a build can settle is what is left.
- [x] **The sprint and the climb written**, for the Apple TV, behind *Sprint screen* and *Climb screen*, each with a demo ride on it and its world behind it: dusk and the sprinting pose, the pass and the climbing pose. What each panel says and every size is in `RatasKit`, tested against the artboards' own numbers. The iPad gets the same artboards scaled. Not built, like the rest. The hill and the bends of the climb, and the streaks and dust of the sprint, are not drawn.
- [x] **Shadows and the blur of speed.** The sun stands still and so does the land, so the land's shadows are worked out once, in `RatasKit`, and written into the pictures a renderer reads: `WorldLand` looks from each place towards the sun through every cube of the loop. The ground beside the road has a picture of its own, an eighth of a metre to a pixel, so that a tree's shadow keeps its shape. The riders and the arch lay their shadows on the road as flat dark shapes, and a rider under a tree is darker. The blur's numbers and its arithmetic are in `WorldBlur`. All of it is tested, and `voxel-still` draws both. In the app the blur is a pass over RealityKit's finished picture, written from Apple's documentation and not built. What only a device can settle is in [Questions about the look](#questions-about-the-look).
- [ ] Everything else.

```
swift test --package-path apple/RatasKit
swift run --package-path apple/RatasKit -c release voxel-still --theme lake --view tv --pacer --out still.ppm
swift run --package-path apple/RatasKit -c release voxel-still --theme dusk --view sprint --pose sprinting --speed 62 \
  --no-blur --out sharp.ppm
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

### Questions about the look

Whether it can be drawn. None of this has been tried on a device or checked against the SDKs:

- **Can RealityKit shade a cube the way the canvas does?** The canvas runs on WebGL with its own shader: a colour for each corner of each face, darker where cubes meet, and edges that catch the light. In RealityKit that takes a custom material or a shader graph, on both iPadOS and tvOS. The first slice goes round the question. It works the light out itself, once, for every colour a face can have, and hands RealityKit a small picture of them and a material that takes no light. That gives the colours, the darker corners and each cube's own shade. Shadows go the same way round: a material that takes no light takes no shadow, so they are worked out beforehand and are in the pictures. It cannot give fog, the bend of the road, the edges of the cubes or the shine of the sun off the road, which all need a shader that runs for every corner or every pixel. Without the shine the sunlit road is a little darker than the canvas's, most at dusk.
- **Light that is worked out once does not turn.** A leg or a spoke carries the light it had standing still. On cubes this small it may never be seen. If it is, the rider needs RealityKit's own light or a shader.
- **Is the blur right on a device?** The canvas draws the world to a buffer and smears it along the direction of travel, 14 samples a pixel, then draws the riders sharp on top. RealityKit has a pass after rendering on iPadOS and tvOS 26, which is handed the picture and how far away each point of it is. The app's blur is written for that pass and has not run. Three things are not known until it does. The pass turns each distance back into a place with the projection it is handed, which holds whichever way the distances are written, but only if the two belong together. The riders are in the same picture as the world, so they are kept sharp by where they are: what is in the room a rider takes on the road is left as it is. How clean the riders' edges come out that way has to be seen. And nothing says in which colour space the picture arrives, so the smear may mix a little darker than the canvas's and the corners may darken by more than a quarter. If the distances come in a form the pass cannot read, the picture is passed on without the blur.
- **Are the shadows right on a device?** A rider's shadow is the rider's own parts in black, laid flat. Where two parts lie over each other the road must darken once and not twice. That leans on RealityKit drawing the whole shadow's depth before its colour, which is what its sort groups are for, and has to be seen. So has whether the shadow, which lies a centimetre over the road, ever flickers against it.
- **Shadows with hard edges.** The canvas's shadows are soft by a few centimetres. Here a place is in the sun or it is not. On the ground the picture is read between its pixels, which softens an edge over an eighth of a metre. On a wall or a tree the shadow changes from one corner of a cube to the next. Whether that reads as the canvas does is for the eye.
- **Does it hold 60 frames a second** on the iPad mini with the blur and half-metre cubes out to 16 m? The canvas says nothing about this: it runs in a desktop browser, and draws all of its 384 m in every frame: about 0.7 million triangles at the lake and at dusk and 0.8 million on the pass, and what is near a second time for the shadows. Here the shadows cost nothing while riding. They cost at the start, away from the screen: a tenth of a second for each 48 m of land, and a second in a build that is not optimised. The riders' colours for every amount of sun are made then too. The blur reads the picture 14 times for every pixel, and the distance as often, which is the most on an Apple TV at 4K. If it does not hold, the blur goes first, then the edges of the cubes.
- **How do cubes meet a street that runs at any angle?** The canvas never has to answer: its road is straight and its bends are a trick. On a real street either the grid lies with the compass and the road's edges are stepped, or the road is a smooth ribbon over land made of cubes.
- **Reduce Motion.** On the canvas the world then stands still, which a mock-up can do. The app has to show a ride. Probably the world moves and the blur, the streaks and the trembling go. The blur already does. The trembling does not yet.
- **The typeface has to ship.** Saira is under the SIL Open Font License, and one variable file has both the weights and the widths (checked in the Google Fonts repository). It is the first thing in the app that is not Apple's or ours.

Where the canvas and the rest of this document pull apart. Each is settled by changing one of them:

- **Three made-up places or Helsinki?** The canvas rides by a lake, at dusk and up a mountain pass. Helsinki has no pass. Either the three are light and season for Helsinki and the generated landscapes, or they are built-in worlds next to it.
- **Only workouts are drawn.** No screen has the gear, the drivetrain drawing or the button between gears and ERG, which are the centre of the gears mode.
- **Intensity or watts?** The canvas's buttons change a workout's intensity by 5%. [Gears and ERG](#gears-and-erg) changes the target by 5 W a press. They may both be right: per cent in a workout, watts in a free ride.
- **Skipping a step and hiding the numbers** are on the canvas and not in [Controls](#controls).
- **A pacer rides ahead** on the canvas's threshold ride. Here bots are off unless chosen.
- **Save or discard?** The canvas asks after a ride. Here a ride is saved to Health, and on the iPad the workout session is already running by then.
- **What is left off a screen.** Here the ride screen always has heart rate, cadence, grade, distance, time and the elevation ahead. On the canvas the elevation ahead is only on a climb. The sprint has no heart rate, cadence, grade, distance or time. The climb has no time and no distance ridden. The iPad ride has no grade.
- **Which end of a bar is quiet?** In the workout bar the minutes to come are dimmed. In the climb's bar the kilometres ridden are grey and those to come are in colour. One rule or the other.
- **Is the world behind the picker and the summary a still?** It is on the canvas. A moving world there is not drawn.
- **Which iPad?** The iPad artboards are 1366 by 1024, a 12.9-inch iPad. The iPad mini, which is the one to hold up on, is 1133 by 744 points: a different shape, with 280 points less height, so the layout has to be drawn again and not scaled.
- **What picks a layout?** The canvas has three for a ride: steady, sprint and climb. Whether the step, the grade or the route decides, and which wins when two apply, is not drawn. Nor is a ride with no workout.
- **Is a ride one thing?** On the canvas a ride is a place and a workout together, picked as one card. Here a route and a workout are picked apart.
- **When does the arch come?** On the iPad artboard, 20 seconds before each step ends. The Apple TV artboard has one arch, 14 seconds ahead when it opens, and none for the steps after it. And what colours the kerb in a ride with no steps?
- **A picture over the ride.** [Picture in picture](#picture-in-picture) wants the numbers kept out from under another app's picture. The canvas has a panel in every corner.
- **Panels at dusk** are tinted purple on the sprint artboard and nowhere else. Either the panels follow the world or they do not.
- **The Apple TV in a ride** has no pause notice and no menu drawn, and no way shown to end a ride on either device.
- **How far off is the steepest part?** The climb artboard says *9.6% in 1.1 km*, with the rider 3.1 km from the top and near the end of kilometre five. By those the 9.6% kilometre begins 0.1 km ahead. The code counts to where it begins and says 0.1 km. The canvas has to say which is meant.
- **What is a step on a climb?** The climb artboard has an arch 60 m ahead that leads to zone 1, and a target of 270 W, but no workout anywhere on it.
- **A sprinter over 999 W.** The sprint's power is drawn with three figures and its tower ends at 700 W. A fourth figure is wider than the panel.
- **The kilometres' figures on the climb** are at weight 600 on the canvas. Here the small figures are said to be at 700.
- **Zone 3 has no colour**, and nothing is drawn above zone 5 except a sprint's red. The red is also two reds: `#ff6b61` on the panels and `#ff5d5d` in the world.

What the code had to decide, because a real ride needs it and the canvas does not show it. Each stands until it is drawn:

- **The cue off target.** The canvas only ever says *On target* and *Paused*. The code says *Below* and *Above* when the power is outside the frame. *Below target* does not fit beside the target at the Apple TV's 30 points.
- **How tall a minute's column is.** The canvas gives heights for its own workout only. The code takes the share of the hardest step's power, raised to one and a half, which gives the canvas's 8 and 3 blocks, and 7 and 3 on the iPad.
- **A screen that is not the artboard's.** The panels are laid out at the artboard's sizes and scaled as one to fit. That is a stand-in for the iPad mini's own layout.
- **Leaving a ride.** The Menu button on the Apple TV, and an *End ride* button under the *Paused* notice on the iPad.
- **A time left of ten minutes or more** is five figures, and on the Apple TV that is wider than the step panel. The code cuts it at the panel's edge. The canvas only shows four.
- **A rider who is nearly stopped gets no arch.** It is stood by the speed of the moment, and under 20 m ahead it would stand on the rider. It comes once the rider moves.
- **Leaving on the Apple TV** leans on the screen itself taking focus, since nothing on it does. Whether the Menu button then goes back, or sends the app away, is only known on an Apple TV.
- **Where a mark's label sits on the sprint's tower.** The canvas places its two by hand. The code stands the watts on the line, keeps two labels 16 apart by moving the lower one down, and keeps both on the tower.
- **What the sprint has added** is the speed now less the speed when the sprint began, to the nearest whole. One second left reads *second to go*. A paused sprint says *Paused* under its seconds.
- **How tall a climb's columns are.** The canvas's rule is kept for a climb that fits: 8 points to begin, and 0.21 for each per cent of each column. A climb that would outgrow the bar's 12 blocks is scaled to fit them.
- **What is left of a climb.** The time is the distance left at the speed of the moment, to the nearest minute. In the last kilometre the line under the gradient says *Last kilometre*.
- **Leaving a sprint or a climb on the iPad** is an *End ride* button at the top, since neither has a pause.
- **The demo rides** go on past their artboards. The sprint counts its ten seconds over and over, with an arch each time. The climb is ridden as efforts of five minutes at 270 W and three at 130 W, which the artboard does not show, and passes its arch 16 seconds in.
- **When the arch goes.** It stands where it was put when 20 seconds of a step were left, however the speed changes after that, and is taken away once the next step has begun and it is out of sight behind. The canvas takes it away 1.8 seconds after the step ends.
- **The kerb in a ride with no steps** takes the colour of the zone the power is in. Near a zone's edge it would flicker, so the ride will have to smooth the power it is coloured by.
- **The sky below the horizon.** The canvas's sky is a whole ball. Here it is a dome that ends a little under the horizon, where the land and the water cover it.
- **How far shadows reach.** The canvas throws them only within 100 m of the rider, since it draws them again for every picture. Worked out once, they lie all round the loop. Nothing further than 89 m from a place shades it, which is how far off the canvas's sun stands.
- **How dark a laid shadow is.** Black, hiding as much of the road as makes the sunlit road the road in shadow: 66% by the lake, 36% at dusk and 73% on the pass. It is right for the road's greys and near enough for the lines on it.
- **What a rider's shadow falls on.** The road, as if it were flat and bare. It does not climb the kerb. Where the road is already in shadow it fades out as a whole, by the sun at its middle, and is not cut along the edge of a tree's shadow. A rider is darkened as a whole too, in nine steps from the open sun to shadow.
- **The arch's shadow** is laid on the road between the kerbs, in squares an eighth of a metre across, and left out where the land already shades the road.
- **The kerb stands on the land.** On the canvas the kerb slides under the rider in steps of 4 m and the land in steps of its own. The loop is a whole number of both, so the two never part, and the kerb is now a part of each 48 m of land and takes the land's shadows.
- **What stays sharp in the blur.** A room around each rider: 0.55 m to either side, 2 m high, and 1.05 m ahead and behind. It starts 3 cm over the road, so the rider's shadow blurs with the road as on the canvas. Under it only the foot of each tyre is kept, with the hand's breadth of road it stands on. The sky is left out of the smear as on the canvas, here by being further off than anything else.
- **The blur works on finished colours.** The canvas smears and darkens the corners before its tone curve. The pictures here are through the curve already, so a bright thing in a corner comes out a little darker than the canvas's: the off-white kerb in the sun by 16 in 255 at the very corner.
- **No shadows on the water.** The canvas's water takes the shadow of the bank and its trees. Here the water is one sheet of one colour, evenly lit to the shore.

## Sources

- Zwift trainer protocol: [the messages, as kept by incyclist](https://github.com/incyclist/devices/blob/main/protos/zwift_hub.proto), [qdomyos-zwift](https://github.com/cagnulein/qdomyos-zwift), [MaximumTrainer's findings](https://github.com/MaximumTrainer/MaximumTrainer_Redux/blob/master/notes/zwift-cog-protocol-findings.md), [my_ride_control, issue 7](https://github.com/Alexey-Stp/my_ride_control/issues/7), [zwift-ride-shifter-controller](https://github.com/richenip/zwift-ride-shifter-controller), [RideBridge](https://github.com/paulwongkwan/RideBridge), [vshift](https://github.com/greatericontop2/vshift), [Makinolo on the Zwift Play](https://www.makinolo.com/blog/2023/10/08/connecting-to-zwift-play-controllers/)
- Faked gears over grade: [zwift-virtual-shifting-mobile](https://github.com/dadepro/zwift-virtual-shifting-mobile)
- KICKR Core 2: [DC Rainmaker's review](https://www.dcrainmaker.com/2025/11/wahoo-kickr-core-2-in-depth-review.html), [Cycling Weekly's review](https://www.cyclingweekly.com/reviews/turbo-trainers-indoor-training/wahoo-kickr-core-2-with-zwift-cog-and-click-review-zwift-ready-smart-trainer-with-premium-features)
- Saira: [the typeface](https://github.com/Omnibus-Type/Saira), [in Google Fonts](https://github.com/google/fonts/tree/main/ofl/saira)
- Apple TV's two sensors: [Wahoo support](https://support.wahoofitness.com/hc/en-us/articles/360001014839-Using-a-Wahoo-Smart-Trainer-with-an-App-on-Apple-TV), [the5krunner on the 2026 Apple TV](https://the5krunner.com/2026/11/13/apple-tv-4k-zwift-initial-sports-review/)
