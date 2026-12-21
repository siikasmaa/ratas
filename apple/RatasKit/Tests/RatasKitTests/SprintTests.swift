import Testing
@testable import RatasKit

// The sprint, held to the numbers of the canvas's Apple TV sprint artboard.
// See "A sprint." under "On each screen" in docs/cycling-app.md.

private let sizes = SprintSizes.appleTV

// The artboard as it opens: 612 W, which is twelve blocks and a little.
@Test func theTowerIsLitToTwelveBlocksAtSixHundredAndTwelveWatts() {
    let says = SprintReadout(DemoSprint().state)
    #expect(says.power == "612")
    #expect(says.lit == 12)
    #expect(says.blocks == [
        .easy, .easy, .easy, .easy, .easy, .medium, .medium, .medium, .hard, .hard, .hard, .hardest, nil, nil,
    ])
}

@Test func aBlockIsGreenThenYellowThenOrangeThenRed() {
    let says = SprintReadout(SprintState(power: 700))
    #expect(says.lit == 14)
    let canvas: [UInt32] = [
        0x5FD39A, 0x5FD39A, 0x5FD39A, 0x5FD39A, 0x5FD39A, 0xFFC53D, 0xFFC53D, 0xFFC53D,
        0xFF9838, 0xFF9838, 0xFF9838, 0xFF6B61, 0xFF6B61, 0xFF6B61,
    ]
    #expect(says.blocks.map { $0?.color } == canvas.map { VoxelColor($0) })
    // The last green block ends at 250 W, the last yellow at 400 and the last orange at 550.
    let ends = Grade.allCases.map { grade in
        (says.blocks.lastIndex(of: grade).map { $0 + 1 } ?? 0) * SprintTower.wattsPerBlock
    }
    #expect(ends == [250, 400, 550, 700])
}

@Test func anUnlitBlockIsFainterThanTheGauges() {
    let says = SprintReadout(SprintState(power: 0))
    #expect(says.lit == 0)
    #expect(says.blocks == Array(repeating: nil, count: 14))
    #expect(SprintColor.unlitOpacity == 0.14)
    #expect(SprintColor.unlitOpacity < LookColor.unlitOpacity)
    #expect(SprintReadout(SprintState(power: 2000)).lit == 14)
}

@Test func theChipIsAllOutInDarkOnRed() {
    let says = SprintReadout(DemoSprint().state)
    #expect(says.zone == .allOut)
    #expect(says.zone.name == "All out")
    #expect(says.zone.color == VoxelColor(0xFF6B61))
    #expect(SprintColor.chipText == VoxelColor(0x1B0D14))
}

// The page's panels: rgba(20,16,34,0.9), with their labels and units in #ded6ea.
@Test func thePanelsAreTheDuskOnes() {
    #expect(SprintColor.panel == VoxelColor(0x141022))
    #expect(SprintColor.panel.hex == 20 << 16 | 16 << 8 | 34)
    #expect(SprintColor.panelOpacity == 0.9)
    #expect(SprintColor.quiet == VoxelColor(0xDED6EA))
}

@Test func theTowerIsSixHundredHighForSevenHundredWatts() {
    #expect(SprintTower.watts == 700)
    #expect(SprintTower.share(watts: 350) == 0.5)
    #expect(SprintTower.share(watts: 560) == 0.8)
    #expect(SprintTower.share(watts: 0) == 0)
    #expect(SprintTower.share(watts: -40) == 0)
    #expect(SprintTower.share(watts: 700) == 1)
    #expect(SprintTower.share(watts: 1100) == 1)
    // Fourteen blocks and the thirteen gaps between them fill the height.
    let filled = sizes.towerBlockHeight * 14 + sizes.towerGap * 13
    #expect(abs(filled - sizes.towerHeight) < 1e-9)
    #expect(abs(sizes.towerBlockHeight - 37.2857) < 1e-4)
}

// The page's two lines: left 0, 224 wide and 5 high, with bottom 547 and bottom 478.
@Test func aMarksLineIsWhereThePageDrawsIt() {
    #expect(sizes.markLine(share: SprintTower.share(watts: 641)) == 547)
    #expect(sizes.markLine(share: SprintTower.share(watts: 560)) == 478)
    // The middle of the line is at the power's share of the height, to within half a point.
    for watts in stride(from: 50, through: 650, by: 7) {
        let middle = sizes.markLine(share: SprintTower.share(watts: watts)) + sizes.markThickness / 2
        #expect(abs(middle - Double(watts) * 600 / 700) <= 0.5)
    }
    // No line leaves the tower: one for no power lies on its foot, and one for 700 W ends at its top.
    #expect(sizes.markLine(share: 0) == 0)
    #expect(sizes.markLine(share: 1) == 595)
}

// The page's two labels: left 236, with bottom 500 and bottom 400.
@Test func theMarksLabelsAreWhereThePageDrawsThem() {
    let says = SprintReadout(DemoSprint().state)
    #expect(says.marks.map(\.figure) == ["641 W", "560 W"])
    #expect(says.marks.map(\.name) == ["Today’s best", "Stay above"])
    #expect(abs(says.marks[0].share - 641.0 / 700) < 1e-12)
    #expect(says.marks[1].share == 0.8)
    #expect(sizes.places(of: says.marks) == [
        SprintMarkPlace(line: 547, label: 500), SprintMarkPlace(line: 478, label: 400),
    ])
    #expect(sizes.markLabelLeft == 236)
    #expect(sizes.markLabelHeight == 84)
    // The same whichever is given first.
    #expect(sizes.places(of: says.marks.reversed()) == [
        SprintMarkPlace(line: 478, label: 400), SprintMarkPlace(line: 547, label: 500),
    ])
}

@Test func aLabelWithNothingInItsWayStandsBesideItsLine() {
    let marks = [SprintMark(watts: 641, name: "Today’s best"), SprintMark(watts: 300, name: "Stay above")]
    let places = sizes.places(of: marks)
    #expect(places[0] == SprintMarkPlace(line: 547, label: 500))
    // 300 W is 257.1 up the tower.
    #expect(places[1] == SprintMarkPlace(line: 255, label: 208))
    #expect(sizes.places(of: [marks[1]]) == [places[1]])
    #expect(sizes.places(of: []) == [])
}

@Test func labelsAreKeptApartAndOnTheTower() {
    func places(_ best: Int, _ floor: Int) -> [SprintMarkPlace] {
        sizes.places(of: [SprintMark(watts: best, name: "Today’s best"), SprintMark(watts: floor, name: "Stay above")])
    }
    // Near the foot the lower label stops at the foot and the higher one moves up.
    #expect(places(60, 30) == [SprintMarkPlace(line: 49, label: 100), SprintMarkPlace(line: 23, label: 0)])
    // At the top the line and the label stay on the tower.
    #expect(places(700, 400) == [SprintMarkPlace(line: 595, label: 516), SprintMarkPlace(line: 340, label: 293)])
    #expect(places(900, 880) == [SprintMarkPlace(line: 595, label: 516), SprintMarkPlace(line: 595, label: 416)])
    // The power to stay above can be the higher of the two.
    #expect(places(560, 641) == [SprintMarkPlace(line: 478, label: 400), SprintMarkPlace(line: 547, label: 500)])
    // Whatever the two powers, the labels are on the tower and do not touch.
    for best in stride(from: 0, through: 800, by: 37) {
        for floor in stride(from: 0, through: 800, by: 41) {
            let labels = places(best, floor).map(\.label)
            #expect(labels.allSatisfy { $0 >= 0 && $0 + sizes.markLabelHeight <= sizes.towerHeight })
            #expect(abs(labels[0] - labels[1]) >= sizes.markLabelHeight + sizes.markLabelGap)
        }
    }
}

@Test func thePanelsSayWhatThePageSays() {
    let says = SprintReadout(DemoSprint().state)
    #expect(says.title == "Sprint 4 of 6")
    #expect(says.left == "9")
    #expect(says.leftLine == "seconds to go")
    #expect(says.speed == "58.4")
    #expect(says.gain == "+21 this sprint")
    #expect(says.tower == "Power tower, at 612 of 700 watts, best sprint today 641 watts")
}

@Test func theWordsFollowTheSprint() {
    var sprint = SprintState(number: 1, count: 8, left: 1, power: 480, speed: 31.2, startSpeed: 34)
    var says = SprintReadout(sprint)
    #expect(says.title == "Sprint 1 of 8")
    #expect(says.left == "1")
    #expect(says.leftLine == "second to go")
    #expect(says.gain == "-3 this sprint")
    // Before the first sprint of the day there is no best to mark.
    #expect(says.marks.isEmpty)
    #expect(says.tower == "Power tower, at 480 of 700 watts")
    sprint.floor = 450
    sprint.left = 0
    sprint.speed = 34.3
    says = SprintReadout(sprint)
    #expect(says.marks.map(\.figure) == ["450 W"])
    #expect(says.left == "0")
    #expect(says.leftLine == "seconds to go")
    #expect(says.gain == "+0 this sprint")
    // A clock that has run over still reads 0.
    #expect(SprintReadout(SprintState(left: -2)).left == "0")
}

@Test func theGainIsToTheNearestWhole() {
    // The page's fourth second: 58.96 km/h, which is 21.56 more than at the start.
    #expect(SprintReadout(SprintState(speed: 58.96, startSpeed: 37.4)).gain == "+22 this sprint")
    #expect(SprintReadout(SprintState(speed: 58.76, startSpeed: 37.4)).gain == "+21 this sprint")
    #expect(SprintReadout(SprintState(speed: 30.6, startSpeed: 34)).gain == "-3 this sprint")
    #expect(SprintReadout(SprintState(speed: 30.4, startSpeed: 34)).gain == "-4 this sprint")
    var sprint = DemoSprint()
    for _ in 0..<3 { sprint.tick() }
    let says = SprintReadout(sprint.state)
    #expect(says.speed == "59.0" && says.gain == "+22 this sprint")
}

// The page's script: power 612 + w, left 9 - n % 10 and speed 58.4 + w * 0.04, a second at a time.
@Test func theDemoRidesThePagesNumbers() {
    var sprint = DemoSprint()
    var powers: [Int] = []
    var lefts: [Int] = []
    var speeds: [String] = []
    var lit: [Int] = []
    for _ in 0..<12 {
        let says = SprintReadout(sprint.state)
        powers.append(sprint.state.power)
        lefts.append(sprint.state.left)
        speeds.append(says.speed)
        lit.append(says.lit)
        sprint.tick()
    }
    #expect(powers == [612, 621, 606, 626, 616, 601, 619, 614, 608, 612, 621, 606])
    #expect(lefts == [9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 9, 8])
    #expect(speeds == ["58.4", "58.8", "58.2", "59.0", "58.6", "58.0", "58.7", "58.5", "58.2", "58.4", "58.8", "58.2"])
    // 626 W rounds up to a thirteenth block.
    #expect(lit == [12, 12, 12, 13, 12, 12, 12, 12, 12, 12, 12, 12])
    #expect(sprint.state.cadence == 118)
    #expect(sprint.state.best == 641 && sprint.state.floor == 560)
    #expect(sprint.state.number == 4 && sprint.state.count == 6)
}

@Test func theDemoStartsOver() {
    let first = DemoSprint()
    var sprint = first
    // The countdown is 10 seconds and the wobble 9, so the two are back in step after 90.
    for second in 1...90 {
        sprint.tick()
        #expect(sprint.state.left == 9 - second % 10)
        #expect(abs(sprint.state.power - 612) <= 14)
    }
    #expect(sprint.state == first.state)
}

@Test func aPausedSprintReadsNothingAndStopsItsClock() {
    var sprint = DemoSprint()
    sprint.tick()
    sprint.pause(true)
    sprint.tick()
    #expect(sprint.state.left == 8)
    #expect(sprint.state.power == 0 && sprint.state.cadence == 0 && sprint.state.speed == 0)
    let says = SprintReadout(sprint.state)
    #expect(says.power == "0")
    #expect(says.lit == 0)
    #expect(says.speed == "0.0")
    #expect(says.left == "8")
    #expect(says.leftLine == "Paused")
    #expect(says.gain == nil)
    // The marks stay where they are.
    #expect(says.marks.count == 2)
    #expect(sprint.state.archAhead == nil)
    #expect(sprint.world.speed == 0 && sprint.world.cadence == 0)
    // The world stands still for any paused sprint, whatever its last speed was.
    let stopped = WorldRide(SprintState(left: 9, cadence: 118, speed: 58, paused: true))
    #expect(stopped.speed == 0 && stopped.cadence == 0 && stopped.archAhead == nil)
    #expect(stopped.zone == .allOut && stopped.nextZone == .one)
    sprint.pause(false)
    #expect(sprint.state.power == 621)
    sprint.tick()
    #expect(sprint.state.left == 7)
}

// The page's world: zone #ff5d5d, next #6fb7ff, gate 145, at 58 km/h and 118 turns a minute.
@Test func theWorldIsAllOutWithAnArchAtTheSprintsEnd() {
    let world = WorldRide(DemoSprint().state)
    #expect(world.zone == .allOut)
    #expect(world.zone.worldColor == VoxelColor(0xFF5D5D))
    #expect(world.nextZone == .one)
    #expect(world.nextZone?.worldColor == VoxelColor(0x6FB7FF))
    #expect(world.speed == 58.4)
    #expect(world.cadence == 118)
    #expect(world.step == 4)
    // The page's 9 seconds at its world's 58 km/h are its 145 m.
    let page = SprintState(left: 9, speed: 58)
    #expect(abs((page.archAhead ?? 0) - 145) < 1e-9)
    #expect(abs((world.archAhead ?? 0) - 146) < 1e-9)
}

@Test func theArchFollowsTheWorkoutRidesRules() {
    #expect(SprintState(left: 0, speed: 58).archAhead == nil)
    #expect(SprintState(left: 21, speed: 58).archAhead == nil)
    #expect(SprintState(left: 20, speed: 58).archAhead != nil)
    #expect(SprintState(left: 9, speed: 58, paused: true).archAhead == nil)
    #expect(SprintState(left: 9, speed: 58, next: nil).archAhead == nil)
    // Too slow to be 20 m from the end: 2 seconds at 30 km/h are 16.7 m, and at 40 km/h 22.2 m.
    #expect(SprintState(left: 2, speed: 30).archAhead == nil)
    #expect(abs((SprintState(left: 2, speed: 40).archAhead ?? 0) - 22.2222) < 1e-3)
    #expect(SprintState(left: 30, speed: 58).zone == .allOut)
}

// The demo rides sprint 4 again and again. Each time round is a step to the world, so the arch comes back.
@Test func theDemoGetsAnArchEachTimeRound() {
    var sprint = DemoSprint()
    #expect(sprint.world.step == 0)
    var motion = WorldMotion(speed: sprint.state.speed, camera: .sprint, start: DemoSprint.start)
    #expect(motion.distance == 205)
    var arches: [Double] = []
    for _ in 0..<25 {
        for _ in 0..<20 {
            motion.advance(by: 0.05, ride: sprint.world, camera: .sprint)
            if let arch = motion.arch, arch != arches.last {
                arches.append(arch)
                #expect(motion.archZone == .one)
            }
        }
        sprint.tick()
    }
    #expect(sprint.world.step == 2)
    #expect(SprintReadout(sprint.state).title == "Sprint 4 of 6")
    // One at the start, and one for each time the countdown began again, 10 and 20 seconds in.
    #expect(arches.count == 3)
    #expect(abs(arches[0] - (205 + 146)) < 1e-6)
    // An arch is about ten seconds of riding beyond the one before.
    #expect(abs(arches[1] - arches[0] - 162) < 4)
    #expect(abs(arches[2] - arches[1] - 162) < 4)
}

@Test func theSizesAreTheSprintArtboards() {
    #expect(sizes.artboard == LookPoint(1920, 1080) && sizes.margin == LookPoint(80, 60))
    #expect(sizes.label == 34 && sizes.chip == 28 && sizes.chipPadding == LookPoint(16, 4))

    #expect(sizes.powerWidth == 480)
    #expect(sizes.powerPadding == LookPadding(top: 36, sides: 36, bottom: 36))
    #expect(sizes.powerRowGap == 26)
    #expect(sizes.power == LookType(204, line: 166, tracking: -5))
    #expect(sizes.powerUnit == 48 && sizes.powerUnitGap == 14)

    #expect(sizes.towerHeight == 600 && sizes.towerBlockWidth == 200 && sizes.towerGap == 6 && sizes.towerEdge == 7)
    #expect(sizes.markWidth == 224 && sizes.markThickness == 5)
    #expect(sizes.markFigure == LookType(34, line: 42) && sizes.markName == LookType(28, line: 42))
    #expect(sizes.markLabelDrop == 47 && sizes.markLabelGap == 16)
    // A line is wider than a block, and its label starts 12 beyond it and ends inside the panel's padding.
    #expect(sizes.markWidth > sizes.towerBlockWidth)
    #expect(sizes.markLabelLeft - sizes.markWidth == 12)
    #expect(sizes.markLabelLeft < sizes.powerWidth - 2 * sizes.powerPadding.sides)

    #expect(sizes.intervalWidth == 420)
    #expect(sizes.intervalPadding == LookPadding(top: 32, sides: 36, bottom: 36))
    #expect(sizes.intervalRowGap == 26)
    #expect(sizes.timeLeft == LookType(228, line: 166, tracking: -5))
    #expect(sizes.timeLeftLine == 30)

    #expect(sizes.speedWidth == 560)
    #expect(sizes.speedPadding == LookPadding(top: 32, sides: 36, bottom: 36))
    #expect(sizes.speedRowGap == 24)
    #expect(sizes.speed == LookType(186, line: 146, tracking: -4))
    #expect(sizes.speedUnit == 44 && sizes.speedUnitGap == 16)

    // It is larger throughout than the workout ride.
    let ride = RideSizes.appleTV
    #expect(sizes.label > ride.label && sizes.chip > ride.chip)
    #expect(sizes.power.size > ride.power.size && sizes.timeLeft.size > ride.timeLeft.size)
    #expect(sizes.speed.size > ride.speed.size && sizes.powerWidth > ride.panelWidth)
}

@Test func theSprintsPanelsFitTheirArtboard() {
    // The power panel is as tall as the artboard between its margins: 960 on the page.
    let height = sizes.artboard.y - 2 * sizes.margin.y
    #expect(height == 960)
    // Under its padding it holds the number's line, the tower, and a row for the label and the chip.
    // A line of Saira is 1.574 times its size, so 1.6 times is room enough for one.
    let room = height - sizes.powerPadding.top - sizes.powerPadding.bottom
    let row = room - (sizes.power.line ?? 0) - sizes.powerRowGap - sizes.towerHeight
    #expect(row == 96)
    #expect(row >= max(sizes.label * 1.6, sizes.chip * 1.6 + 2 * sizes.chipPadding.y))
    // The panels on the right leave the middle of the road clear, and do not meet.
    let left = sizes.margin.x + sizes.powerWidth
    let right = sizes.artboard.x - sizes.margin.x - sizes.speedWidth
    #expect(right - left > 700)
    let interval = sizes.intervalPadding.top + sizes.label * 1.6 + sizes.intervalRowGap * 2
        + (sizes.timeLeft.line ?? 0) + sizes.timeLeftLine * 1.6 + sizes.intervalPadding.bottom
    let speed = sizes.speedPadding.top + sizes.label * 1.6 + sizes.speedRowGap
        + (sizes.speed.line ?? 0) + sizes.speedPadding.bottom
    #expect(interval + speed < height)
}
