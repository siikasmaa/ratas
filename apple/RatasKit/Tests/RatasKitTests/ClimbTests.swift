import Testing
@testable import RatasKit

// The climb's screen, held to the canvas's Apple TV mountain climb artboard.
// See "A climb." under "On each screen" in docs/cycling-app.md.

private let pass = DemoClimb.stonewallPass
/// The canvas's rider is near the end of kilometre five.
private let canvasPosition = 4900.0
private let canvasSpeed = 13.6

@Test func aClimbIsAsLongAsItsKilometres() {
    #expect(pass.name == "Stonewall Pass")
    #expect(pass.length == 8000)
    #expect(pass.kilometre(at: 0) == 0)
    #expect(pass.kilometre(at: canvasPosition) == 4)
    #expect(pass.kilometre(at: 5000) == 5)
    // The top is in the last kilometre, and a place off the climb is kept on it.
    #expect(pass.kilometre(at: 8000) == 7)
    #expect(pass.kilometre(at: 9500) == 7)
    #expect(pass.kilometre(at: -20) == 0)
    #expect(pass.gradient(at: canvasPosition) == 8.2)
    #expect(pass.gradient(at: 5000) == 9.6)
    #expect(pass.distanceLeft(from: canvasPosition) == 3100)
    #expect(pass.distanceLeft(from: 9500) == 0)
}

@Test func aClimbRisesByItsGradients() {
    // The whole of the canvas's climb: 586 m.
    #expect(abs(pass.heightLeft(from: 0) - 586) < 1e-9)
    // From the canvas's rider: 8.2 m of kilometre five, then 96, 73 and 60.
    #expect(abs(pass.heightLeft(from: canvasPosition) - 237.2) < 1e-9)
    #expect(pass.heightLeft(from: 8000) == 0)
    #expect(abs(Climb.climbingRate(speed: canvasSpeed, gradient: 8.2) - 1115.2) < 1e-9)
    #expect(Climb.minutes(for: 3100, speed: canvasSpeed) == 14)
    // Under 1 km/h there is no time.
    #expect(Climb.minutes(for: 3100, speed: 0) == nil)
    #expect(Climb.minutes(for: 3100, speed: 0.99) == nil)
    #expect(Climb.minutes(for: 3100, speed: 1) == 186)
}

@Test func theSteepestKilometreOfAClimbIsLookedForAhead() {
    let steepest = pass.steepestAhead(from: canvasPosition)
    #expect(steepest?.gradient == 9.6)
    #expect(steepest?.kilometre == 5)
    #expect(steepest?.foot == 100)
    #expect(steepest?.end == 1100)
    // In the steepest kilometre itself, it is the steepest of what is left.
    #expect(pass.steepestAhead(from: 5600) == ClimbSteepest(gradient: 7.3, kilometre: 6, foot: 400, end: 1400))
    // Of two as steep as each other it is the nearer.
    #expect(pass.steepestAhead(from: 2500)?.gradient == 9.6)
    #expect(Climb("Even", gradients: [4, 7, 7]).steepestAhead(from: 0)?.kilometre == 1)
    #expect(pass.steepestAhead(from: 7200) == nil)
    #expect(Climb("Nothing", gradients: []).steepestAhead(from: 0) == nil)
}

@Test func theKilometresOfTheClimbAreInTheCanvassColours() {
    let kilometres = ClimbProfile.kilometres(of: pass, at: canvasPosition, most: 12)
    #expect(kilometres.map(\.figure) == ["5.1%", "6.4%", "7.8%", "8.2%", "8.2%", "9.6%", "7.3%", "6.0%"])
    #expect(kilometres.map(\.grade) == [.easy, .medium, .hard, .hard, .hard, .hardest, .medium, .easy])
    #expect(kilometres.map(\.grade.color.hex) == [
        0x5FD39A, 0xFFC53D, 0xFF9838, 0xFF9838, 0xFF9838, 0xFF6B61, 0xFFC53D, 0x5FD39A,
    ])
    #expect(kilometres.allSatisfy { kilometre in kilometre.columns.allSatisfy { $0.grade == kilometre.grade } })
    // Green under 6.2%, yellow under 7.6%, orange under 9% and red above.
    let edges = Climb("Edges", gradients: [6.1, 6.2, 7.5, 7.6, 8.9, 9])
    #expect(ClimbProfile.kilometres(of: edges, at: 0, most: 12).map(\.grade) == [
        .easy, .medium, .medium, .hard, .hard, .hardest,
    ])
}

// The heights are the page's script run under Node: a height that starts at 8 and rises by the
// gradient times 0.21 a column, in whole blocks of 8.
@Test func theColumnsOfTheClimbRiseAsOnTheCanvas() {
    let kilometres = ClimbProfile.kilometres(of: pass, at: canvasPosition, most: 12)
    #expect(kilometres.map { $0.columns.map(\.blocks) } == [
        [1, 1, 1, 2, 2, 2], [2, 2, 2, 2, 3, 3], [3, 3, 3, 4, 4, 4], [4, 4, 5, 5, 5, 5],
        [6, 6, 6, 6, 6, 7], [7, 7, 7, 8, 8, 8], [8, 9, 9, 9, 9, 9], [9, 10, 10, 10, 10, 10],
    ])
    #expect(ClimbProfile.rise(of: pass, most: 12) == 0.21)
    // A column of the page is its blocks times 8, less the gap over the top one.
    let sizes = ClimbSizes.appleTV
    #expect(sizes.columnHeight(blocks: 1) == 6)
    #expect(sizes.columnHeight(blocks: 10) == 78)
    #expect(sizes.columnHeight(blocks: 0) == 0)
}

@Test func whatHasBeenRiddenOfTheClimbLosesItsColour() {
    let kilometres = ClimbProfile.kilometres(of: pass, at: canvasPosition, most: 12)
    let columns = kilometres.flatMap(\.columns)
    #expect(columns.count == 48)
    // The canvas is in the last column of kilometre five.
    #expect(columns[..<29].allSatisfy { $0.time == .ridden })
    #expect(columns[29].time == .now)
    #expect(columns[30...].allSatisfy { $0.time == .toCome })
    #expect(columns[0].color == VoxelColor(0xFFFFFF) && columns[0].opacity == 0.3)
    #expect(columns[29].color == VoxelColor(0xFFFFFF) && columns[29].opacity == 1)
    #expect(columns[30].color == VoxelColor(0xFF6B61) && columns[30].opacity == 1)
    #expect(columns[47].color == VoxelColor(0x5FD39A))
    // The figures of the four kilometres behind are grey, and the current one is still white.
    #expect(kilometres.map(\.ridden) == [true, true, true, true, false, false, false, false])
    #expect(kilometres.map(\.ink.hex) == [
        0xA9B8C6, 0xA9B8C6, 0xA9B8C6, 0xA9B8C6, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF,
    ])
}

@Test func theCurrentColumnOfTheClimbFollowsTheRider() {
    func now(_ position: Double) -> Int? {
        ClimbProfile.kilometres(of: pass, at: position, most: 12).flatMap(\.columns).firstIndex { $0.time == .now }
    }
    #expect(now(0) == 0)
    #expect(now(166) == 0)
    #expect(now(167) == 1)
    #expect(now(5000) == 30)
    // At the top the rider is still in the last column, and every kilometre but the last is ridden.
    #expect(now(8000) == 47)
    let top = ClimbProfile.kilometres(of: pass, at: 8000, most: 12)
    #expect(top.map(\.ridden) == [true, true, true, true, true, true, true, false])
    #expect(ClimbProfile.kilometres(of: pass, at: 5000, most: 12).map(\.ridden) == [
        true, true, true, true, true, false, false, false,
    ])
}

@Test func theClimbsPanelsSayWhatTheCanvasSays() {
    let says = ClimbReadout(pass, at: canvasPosition, speed: canvasSpeed)
    #expect(says.gradient == "8.2")
    #expect(says.climbing == "1,115 m/h vertical")
    #expect(says.name == "Stonewall Pass")
    #expect(says.toTheTop == "3.1 km to the top")
    #expect(says.up == "237 m up, about 14 min")
    #expect(says.kilometres == ClimbProfile.kilometres(of: pass, at: canvasPosition, most: 12))
    #expect(says.profile
        == "Climb profile by kilometre: 5, 6, 8, 8, 8, 10, 7 and 6 percent. You are near the end of kilometre five.")
}

// The canvas's line is "9.6% in 1.1 km", beside "3.1 km to the top" of 8 with the sixth kilometre
// the steepest. Those do not agree: that kilometre begins 0.1 km ahead and ends 1.1 km ahead.
@Test func theSteepestPartAheadIsCountedToWhereItBegins() {
    #expect(ClimbReadout(pass, at: canvasPosition, speed: canvasSpeed).ahead == "9.6% in 0.1 km")
    // The canvas's words, for a rider who is 1.1 km short of it.
    #expect(ClimbReadout(pass, at: 3900, speed: canvasSpeed).ahead == "9.6% in 1.1 km")
    #expect(ClimbReadout(pass, at: 0, speed: canvasSpeed).ahead == "9.6% in 5.0 km")
    // In the steepest kilometre it is the steepest of what is left, which begins where this one ends.
    #expect(ClimbReadout(pass, at: 5600, speed: canvasSpeed).ahead == "7.3% in 0.4 km")
    #expect(ClimbReadout(pass, at: 6999, speed: canvasSpeed).ahead == "6.0% in 0.0 km")
    #expect(ClimbReadout(pass, at: 7000, speed: canvasSpeed).ahead == "Last kilometre")
}

@Test func theProfileIsReadOutInTheCanvassWords() {
    func place(_ position: Double) -> String {
        let words = ClimbReadout(pass, at: position, speed: canvasSpeed).profile
        return String(words.dropFirst("Climb profile by kilometre: 5, 6, 8, 8, 8, 10, 7 and 6 percent. ".count))
    }
    #expect(place(0) == "You are at the start of kilometre one.")
    #expect(place(333) == "You are at the start of kilometre one.")
    #expect(place(334) == "You are in the middle of kilometre one.")
    #expect(place(2666) == "You are in the middle of kilometre three.")
    #expect(place(2667) == "You are near the end of kilometre three.")
    #expect(place(8000) == "You are near the end of kilometre eight.")
    // A count is a word up to twenty.
    #expect(ClimbReadout.word(1) == "one" && ClimbReadout.word(12) == "twelve" && ClimbReadout.word(20) == "twenty")
    #expect(ClimbReadout.word(21) == "21" && ClimbReadout.word(0) == "0")
    #expect(ClimbReadout(Climb("One", gradients: [7.4]), at: 0, speed: 12).profile
        == "Climb profile by kilometre: 7 percent. You are at the start of kilometre one.")
    #expect(ClimbReadout(Climb("Two", gradients: [7.4, 3.5]), at: 0, speed: 12).profile
        == "Climb profile by kilometre: 7 and 4 percent. You are at the start of kilometre one.")
    #expect(ClimbReadout(Climb("Nothing", gradients: []), at: 0, speed: 12).profile == "Climb profile")
}

@Test func theClimbsPanelsHaveSomethingToSayAnywhereOnIt() {
    let foot = ClimbReadout(pass, at: 0, speed: 18)
    #expect(foot.gradient == "5.1")
    #expect(foot.toTheTop == "8.0 km to the top")
    #expect(foot.up == "586 m up, about 27 min")
    // Nothing is ahead of the last kilometre but the top.
    let last = ClimbReadout(pass, at: 7400, speed: 15)
    #expect(last.gradient == "6.0")
    #expect(last.ahead == "Last kilometre")
    #expect(last.toTheTop == "0.6 km to the top")
    #expect(last.up == "36 m up, about 2 min")
    // A rider who has stopped is given no time and climbs at nothing.
    let stopped = ClimbReadout(pass, at: canvasPosition, speed: 0)
    #expect(stopped.up == "237 m up")
    #expect(stopped.climbing == "0 m/h vertical")
    // A kilometre that goes down is not climbed.
    let dip = Climb("Dip", gradients: [6, -2, 7])
    #expect(ClimbReadout(dip, at: 1500, speed: 30).gradient == "-2.0")
    #expect(ClimbReadout(dip, at: 1500, speed: 30).climbing == "0 m/h vertical")
    #expect(ClimbReadout(dip, at: 1500, speed: 30).up == "60 m up, about 3 min")
    // Where the top is lower than the rider, the height left is not shown below 0.
    let over = Climb("Over", gradients: [5, -3])
    #expect(over.heightLeft(from: 1500) == -15)
    #expect(ClimbReadout(over, at: 1500, speed: 30).up == "0 m up, about 1 min")
    // A climb of nothing has nothing to draw, and its panels still have their words.
    let nothing = ClimbReadout(Climb("Nothing", gradients: []), at: 0, speed: 12)
    #expect(nothing.kilometres.isEmpty)
    #expect(nothing.gradient == "0.0" && nothing.ahead == "Last kilometre")
    #expect(nothing.toTheTop == "0.0 km to the top" && nothing.up == "0 m up, about 0 min")
}

@Test func aClimbsBigFiguresHaveACommaBeforeEveryThree() {
    #expect(ClimbReadout.thousands(0) == "0")
    #expect(ClimbReadout.thousands(999) == "999")
    #expect(ClimbReadout.thousands(1115) == "1,115")
    #expect(ClimbReadout.thousands(12_345) == "12,345")
    #expect(ClimbReadout.thousands(1_000_000) == "1,000,000")
    #expect(ClimbReadout.thousands(-1500) == "-1,500")
    let alp = Climb("Alp", gradients: Array(repeating: 8.5, count: 14))
    #expect(ClimbReadout(alp, at: 0, speed: 12).up == "1,190 m up, about 70 min")
}

@Test func aClimbTooTallForTheBarIsDrawnSmaller() {
    // 1,800 m: by the canvas's rule the last column would be 29 blocks.
    let tall = Climb("Tall", gradients: Array(repeating: 9, count: 20))
    #expect(abs(ClimbProfile.rise(of: tall, most: 12) - 88.0 / 1080) < 1e-12)
    let blocks = ClimbProfile.kilometres(of: tall, at: 0, most: 12).flatMap(\.columns).map(\.blocks)
    #expect(blocks.count == 120)
    #expect(blocks.last == 12)
    #expect(blocks.first == 1)
    #expect(zip(blocks, blocks.dropFirst()).allSatisfy { $0 <= $1 })
    // A low climb keeps the canvas's scale, and so stays low.
    let low = Climb("Low", gradients: [4, 5])
    #expect(ClimbProfile.rise(of: low, most: 12) == 0.21)
    #expect(ClimbProfile.kilometres(of: low, at: 0, most: 12).last?.columns.last?.blocks == 2)
    // The scale is set by the highest point, which a dip puts before the top. No column is less than a block.
    let dip = Climb("Dip", gradients: Array(repeating: 10, count: 9) + [-10, -10, -10, -10, -10, -10, -10, -10, -10])
    let dipped = ClimbProfile.kilometres(of: dip, at: 0, most: 12).flatMap(\.columns).map(\.blocks)
    #expect(abs(ClimbProfile.rise(of: dip, most: 12) - 88.0 / 540) < 1e-12)
    #expect(dipped.max() == 12)
    #expect(dipped[53] == 12)
    // Only the columns about the top are as high as the bar, and half way up is half way up it.
    #expect(dipped.filter { $0 == 12 }.count == 5)
    #expect(dipped[26] == 7)
    #expect(dipped.min() == 1)
    #expect(ClimbProfile.kilometres(of: Climb("Down", gradients: [-5, -5]), at: 0, most: 12)
        .flatMap(\.columns).allSatisfy { $0.blocks == 1 })
    // A bar with fewer blocks is filled the same way.
    #expect(ClimbProfile.kilometres(of: pass, at: 0, most: 6).flatMap(\.columns).map(\.blocks).max() == 6)
}

@Test func theClimbsSizesAreTheArtboards() {
    let sizes = ClimbSizes.appleTV
    #expect(sizes.gradient == LookType(172, line: 124, tracking: -3))
    #expect(sizes.gradientUnit == 56 && sizes.gradientUnitGap == 12)
    #expect(sizes.barHeight == 160 && sizes.barGap == 44)
    #expect(sizes.nameWidth == 324 && sizes.nameRowGap == 2)
    #expect(sizes.name.size == 34 && sizes.distance.size == 30 && sizes.height.size == 28)
    // The name's lines are 1.22 times their type, and the three of them fit the bar.
    for type in [sizes.name, sizes.distance, sizes.height] {
        #expect(abs((type.line ?? 0) - type.size * 1.22) < 1e-9)
    }
    let lines = [sizes.name, sizes.distance, sizes.height].reduce(0) { $0 + ($1.line ?? 0) }
    #expect(lines + 2 * sizes.nameRowGap <= sizes.barHeight)
    #expect(sizes.profileHeight == 132 && sizes.kilometreGap == 5)
    #expect(sizes.figure == LookType(26, line: 30) && sizes.figureGap == 6)
    #expect(sizes.columnGap == 4 && sizes.block == 6 && sizes.blockGap == 2)
    #expect(sizes.block + sizes.blockGap == ClimbProfile.pitch)
    #expect(ClimbProfile.columns == 6)
    // The tallest column fits under its figure, and one block more would not.
    let over = (sizes.figure.line ?? 0) + sizes.figureGap
    #expect(over + sizes.columnHeight(blocks: sizes.profileBlocks) <= sizes.profileHeight)
    #expect(over + sizes.columnHeight(blocks: sizes.profileBlocks + 1) > sizes.profileHeight)
    #expect(sizes.profileHeight <= sizes.barHeight)
    #expect(sizes.profileBlocks == 12)
    #expect(LookColor.barOpacity == 0.92 && ClimbProfile.riddenOpacity == 0.3)
    #expect(ClimbProfile.start == 8 && ClimbProfile.rise == 0.21)
}

// The panels the climb shares with the workout ride, held to the climb's own page.
@Test func theRestOfTheClimbsSizesAreTheWorkoutRides() {
    let sizes = ClimbSizes.appleTV.ride
    #expect(sizes.artboard == LookPoint(1920, 1080) && sizes.margin == LookPoint(80, 60))
    #expect(sizes.panelWidth == 400 && sizes.panelGap == 24)
    // Power and the gradient lead their stacks. The body and the speed are second.
    #expect(sizes.leadPadding == LookPadding(top: 28, sides: 32, bottom: 30) && sizes.leadRowGap == 20)
    #expect(sizes.secondPadding == LookPadding(top: 26, sides: 32, bottom: 26) && sizes.secondRowGap == 16)
    #expect(sizes.label == 30 && sizes.secondLine == 30)
    #expect(sizes.chip == 26 && sizes.chipPadding == LookPoint(16, 4))
    #expect(sizes.power == LookType(166, line: 124, tracking: -3) && sizes.powerUnit == 44 && sizes.unitGap == 14)
    #expect(sizes.gaugeBlock == 34 && sizes.gaugeGap == 4 && sizes.gaugeEdge == 5)
    #expect(sizes.targetFrame == 4 && sizes.gaugeRise == 12)
    #expect(sizes.speed == LookType(112, line: 82, tracking: -2) && sizes.speedUnit == 34)
    #expect(sizes.body == LookType(92, line: 68) && sizes.bodyGap == 20)
    // Heart rate and cadence have no unit under them on a climb.
    #expect(sizes.bodyUnit == nil)
    #expect(sizes.barPadding.sides == 32)
    // The white panel's quiet colour.
    #expect(LookColor.quietOnWhite == VoxelColor(0x43566A) && LookColor.ground == VoxelColor(0x0E1824))
    var ride = RideSizes.appleTV
    ride.bodyUnit = nil
    #expect(sizes == ride)
}

@Test func theDemoClimbOpensAsTheCanvasDoes() {
    let ride = DemoClimb()
    #expect(ride.climb == pass)
    #expect(ride.position == canvasPosition)
    #expect(ride.state.ftp == 250)
    #expect(ride.state.grade == 8.2)
    let says = WorkoutRideReadout(ride.state)
    #expect(says.zone == .five)
    #expect(says.zone.color == VoxelColor(0xFF9838))
    #expect(says.power == "268")
    #expect(says.lit == 13)
    #expect(says.target == 270)
    #expect(says.cue == .onTarget)
    #expect(says.speed == "13.6")
    #expect(says.heartRate == "171")
    #expect(says.cadence == "72")
    // The frame around 270 W starts at 62.5% of the gauge.
    #expect(abs(PowerGauge.frame(target: 270).start - 0.625) < 1e-9)
    let climb = ClimbReadout(ride.climb, at: ride.position, speed: ride.state.speed)
    #expect(climb.ahead == "9.6% in 0.1 km")
    #expect(climb.toTheTop == "3.1 km to the top")
    #expect(climb.up == "237 m up, about 14 min")
    #expect(climb.climbing == "1,115 m/h vertical")
}

@Test func theWorldOfTheDemoClimbHasAnArchSixtyMetresAhead() {
    let world = DemoClimb().world
    #expect(world.speed == canvasSpeed)
    #expect(world.cadence == 72)
    #expect(world.zone == .five)
    // The arch leads to zone 1, the canvas's blue.
    #expect(world.nextZone == .one)
    #expect(PowerZone.one.color == VoxelColor(0x6FB7FF))
    #expect(world.step == 4)
    let ahead = world.archAhead ?? 0
    #expect(ahead >= 60 && ahead < 61)
    #expect(DemoClimb.start == 100)
    #expect(DemoClimb.workout.steps.count == 12)
    #expect(DemoClimb.workout.place(at: 1244) == WorkoutPlace(index: 4, left: 16, end: 1260))
}

// The page's wobble: 0, 3, -2, 4, 1 and -3 W about 268, a turn of the pedals more above 2, and 0.03 km/h a watt.
@Test func theDemoClimbWobblesAsThePageDoes() {
    var ride = DemoClimb()
    var power: [Int] = []
    var cadence: [Int] = []
    var speed: [String] = []
    for _ in 0..<6 {
        power.append(ride.state.power)
        cadence.append(ride.state.cadence)
        speed.append(Readout.tenths(ride.state.speed))
        ride.tick()
    }
    #expect(power == [268, 271, 266, 272, 269, 265])
    #expect(cadence == [72, 73, 72, 73, 72, 72])
    #expect(speed == ["13.6", "13.7", "13.5", "13.7", "13.6", "13.5"])
    #expect(ride.state.power == 268)
    #expect(ride.state.heartRate == 171)
    #expect(ride.state.elapsed == 1250)
    #expect(ride.position > canvasPosition + 22 && ride.position < canvasPosition + 23)
}

@Test func theDemoClimbRidesThroughTheArchAndOnToTheTop() {
    var ride = DemoClimb()
    for _ in 0..<16 { ride.tick() }
    // The recovery: zone 1 at 130 W, and slower by as much.
    #expect(ride.state.place?.index == 5)
    #expect(ride.state.target == 130)
    #expect(ride.state.zone == .one)
    #expect(ride.world.archAhead == nil)
    #expect(ride.state.speed < 7)
    #expect(ride.climb.kilometre(at: ride.position) == 4)
    // The speed is the power over the gradient: the canvas's at its own, and less where it is steeper.
    #expect(DemoClimb.speed(watts: 270, gradient: 8.2) == canvasSpeed)
    #expect(abs(DemoClimb.speed(watts: 270, gradient: 9.6) - 11.6166666) < 1e-6)
    #expect(abs(DemoClimb.speed(watts: 130, gradient: 8.2) - 6.5481481) < 1e-6)
    // A kilometre flatter than 3% is ridden as 3%.
    #expect(abs(DemoClimb.speed(watts: 270, gradient: 3) - 37.1733333) < 1e-6)
    #expect(abs(DemoClimb.speed(watts: 270, gradient: 0) - 37.1733333) < 1e-6)
    // It stays on the climb, and begins again from the foot when it is over the top.
    var last = ride.position
    var tops = 0
    for _ in 0..<7200 {
        ride.tick()
        #expect(ride.position >= 0 && ride.position < ride.climb.length)
        #expect(ride.state.elapsed >= 0 && ride.state.elapsed < DemoClimb.workout.seconds)
        #expect(ride.state.grade == ride.climb.gradient(at: ride.position))
        if ride.position < last { tops += 1 }
        last = ride.position
    }
    #expect(tops >= 2)
}
