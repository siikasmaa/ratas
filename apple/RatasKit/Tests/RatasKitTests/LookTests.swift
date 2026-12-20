import Testing
@testable import RatasKit

// The outlines in the canvas's stylesheet, for a box 400 by 200.
@Test func aPanelsCornersAreTwoStepsOfSeven() {
    let outline = SteppedCorners.panel.outline(width: 400, height: 200)
    let canvas: [(Double, Double)] = [
        (0, 14), (7, 14), (7, 7), (14, 7), (14, 0),
        (386, 0), (386, 7), (393, 7), (393, 14), (400, 14),
        (400, 186), (393, 186), (393, 193), (386, 193), (386, 200),
        (14, 200), (14, 193), (7, 193), (7, 186), (0, 186),
    ]
    #expect(outline == canvas.map { LookPoint($0.0, $0.1) })
}

@Test func aChipsCornersAreOneStepOfFive() {
    let outline = SteppedCorners.chip.outline(width: 100, height: 40)
    let canvas: [(Double, Double)] = [
        (0, 5), (5, 5), (5, 0), (95, 0), (95, 5), (100, 5),
        (100, 35), (95, 35), (95, 40), (5, 40), (5, 35), (0, 35),
    ]
    #expect(outline == canvas.map { LookPoint($0.0, $0.1) })
}

@Test func aSmallShapeKeepsItsStepsApart() {
    let outline = SteppedCorners.panel.outline(width: 16, height: 16)
    #expect(outline.count == 20)
    #expect(outline.allSatisfy { $0.x >= 0 && $0.x <= 16 && $0.y >= 0 && $0.y <= 16 })
    #expect(outline[4] == LookPoint(8, 0))
}

@Test func zonesAreSharesOfFtpAsOnTheCanvas() {
    #expect(PowerZone.of(watts: 120, ftp: 250) == .one)
    #expect(PowerZone.of(watts: 139, ftp: 250) == .one)
    #expect(PowerZone.of(watts: 140, ftp: 250) == .two)
    #expect(PowerZone.of(watts: 150, ftp: 250) == .two)
    #expect(PowerZone.of(watts: 225, ftp: 250) == .four)
    #expect(PowerZone.of(watts: 240, ftp: 250) == .four)
    #expect(PowerZone.of(watts: 262, ftp: 250) == .four)
    #expect(PowerZone.of(watts: 264, ftp: 250) == .five)
    #expect(PowerZone.four.color == VoxelColor(0xFFC53D))
    #expect(PowerZone.four.name == "Zone 4")
    #expect(PowerZone.allOut.name == "All out")
    #expect(PowerZone.allOut.color != PowerZone.allOut.worldColor)
}

@Test func aClimbIsGradedByItsGradient() {
    #expect([5.1, 6.4, 7.8, 8.2, 9.6].map { Grade.of(gradient: $0) } == [.easy, .medium, .hard, .hard, .hardest])
}

@Test func theGaugeLightsABlockForEveryTwentyWatts() {
    #expect(PowerGauge.lit(watts: 243) == 12)
    #expect(PowerGauge.lit(watts: 250) == 13)
    #expect(PowerGauge.lit(watts: 0) == 0)
    #expect(PowerGauge.lit(watts: 900) == 20)
    // 240 W on the canvas: the frame starts at 55% and is 10% wide.
    let frame = PowerGauge.frame(target: 240)
    #expect(abs(frame.start - 0.55) < 1e-9)
    #expect(abs(frame.width - 0.1) < 1e-9)
    #expect(PowerGauge.frame(target: 0).start == 0)
    #expect(abs(PowerGauge.frame(target: 500).start - 0.9) < 1e-9)
}

@Test func theSprintTowerIsGradedByWatts() {
    #expect(SprintTower.lit(watts: 612) == 12)
    #expect((0..<14).map { SprintTower.grade(block: $0) } == [
        .easy, .easy, .easy, .easy, .easy, .medium, .medium, .medium, .hard, .hard, .hard, .hardest, .hardest, .hardest,
    ])
}

@Test func theClockRunsPastAnHour() {
    #expect(Readout.clock(0) == "0:00")
    #expect(Readout.clock(307) == "5:07")
    #expect(Readout.clock(3600) == "60:00")
    #expect(Readout.tenths(36.04) == "36.0")
    #expect(Readout.tenths(19.96) == "20.0")
    #expect(Readout.tenths(0) == "0.0")
}

@Test func aWorkoutKnowsWhereAMomentIs() {
    let workout = DemoRide.workout
    #expect(workout.seconds == 3600)
    #expect(workout.place(at: 0) == WorkoutPlace(index: 0, left: 600, end: 600))
    #expect(workout.place(at: 2086) == WorkoutPlace(index: 3, left: 14, end: 2100))
    #expect(workout.place(at: 2592) == WorkoutPlace(index: 5, left: 408, end: 3000))
    #expect(workout.place(at: 3600) == WorkoutPlace(index: 6, left: 0, end: 3600))
    #expect(Workout("Empty", steps: []).place(at: 0) == nil)
    #expect(workout.title(of: 3) == "Threshold 2 of 3")
    #expect(workout.title(of: 2) == "Recovery")
    #expect(workout.watts(of: 1, intensity: 105) == 252)
    #expect(Workout.intensity(130, pressed: true) == 130)
    #expect(Workout.intensity(70, pressed: false) == 70)
    #expect(Workout.intensity(100, pressed: true) == 105)
}

// The iPad artboard as it opens: 43:12 into the workout, in the third threshold step.
@Test func thePanelsSayWhatTheCanvasSays() {
    let ride = DemoRide()
    let says = WorkoutRideReadout(ride.state)
    #expect(says.zone == .four)
    #expect(says.power == "243")
    #expect(says.lit == 12)
    #expect(says.target == 240)
    #expect(says.cue == .onTarget)
    #expect(says.speed == "36.2")
    #expect(says.step == "Threshold 3 of 3")
    #expect(says.left == "6:48")
    #expect(says.next == "Next: Cool-down, 120 W")
    #expect(says.nextShort == "Next: Cool-down")
    #expect(says.nextInfo == "10:00 at 120 W")
    #expect(says.nextZone == .one)
    #expect(says.heartRate == "163")
    #expect(says.cadence == "92")
    #expect(says.workout == "Threshold 3 × 10")
    #expect(says.progress == "43:12 of 60:00")
    #expect(says.distance == "23.5 km")
    #expect(says.grade == "1.2% climb")
    #expect(says.intensity == "100%")
}

@Test func intensityMovesTheTargetAndTheZone() {
    var ride = DemoRide()
    for _ in 0..<3 { ride.changeIntensity(up: true) }
    #expect(ride.state.intensity == 115)
    #expect(ride.state.target == 276)
    #expect(ride.state.zone == .five)
    #expect(WorkoutRideReadout(ride.state).next == "Next: Cool-down, 138 W")
}

@Test func aPausedRideReadsNothingAndStopsItsClock() {
    var ride = DemoRide()
    ride.pause(true)
    ride.tick()
    #expect(ride.state.elapsed == 2592)
    #expect(ride.state.power == 0 && ride.state.cadence == 0 && ride.state.speed == 0)
    let says = WorkoutRideReadout(ride.state)
    #expect(says.cue == .paused)
    #expect(says.speed == "0.0")
    #expect(ride.state.archAhead == nil)
    ride.pause(false)
    ride.tick()
    #expect(ride.state.elapsed == 2593)
    #expect(ride.state.power > 0)
}

@Test func skippingGoesToTheNextStepAndStopsAtTheLast() {
    var ride = DemoRide()
    ride.skip()
    #expect(ride.state.elapsed == 3000)
    #expect(ride.state.place?.index == 6)
    #expect(ride.state.zone == .one)
    ride.skip()
    #expect(ride.state.elapsed == 3000)
    #expect(WorkoutRideReadout(ride.state).next == "Next: Finish")
}

@Test func theArchComesTwentySecondsBeforeAStepEnds() {
    var ride = DemoRide(elapsed: 2979)
    #expect(ride.state.archAhead == nil)
    ride.tick()
    #expect(ride.state.place?.left == 20)
    let ahead = ride.state.archAhead ?? 0
    #expect(abs(ahead - 20 * ride.state.speed / 3.6) < 1e-9)
    #expect(ahead > 190 && ahead < 210)
    #expect(ride.state.nextZone == .one)
}

@Test func aMinuteOfTheWorkoutIsAColumn() {
    let tv = ProfileColumn.columns(of: DemoRide.workout, elapsed: 2086, intensity: 100, ftp: 250, most: 8)
    #expect(tv.count == 60)
    // Threshold is 8 blocks and recovery 3 on the Apple TV, as on the canvas.
    #expect(tv[10].blocks == 8 && tv[10].zone == .four)
    #expect(tv[20].blocks == 3 && tv[20].zone == .one)
    #expect(tv[0].zone == .two)
    #expect(tv[33].time == .ridden && tv[34].time == .now && tv[35].time == .toCome)
    let pad = ProfileColumn.columns(of: DemoRide.workout, elapsed: 2592, intensity: 100, ftp: 250, most: 7)
    #expect(pad[10].blocks == 7 && pad[20].blocks == 3)
    #expect(pad[43].time == .now)
    #expect(tv.allSatisfy { $0.blocks >= 1 && $0.blocks <= 8 })
}

@Test func theSizesAreTheArtboards() {
    #expect(RideSizes.appleTV.panelWidth == 400 && RideSizes.iPad.panelWidth == 296)
    #expect(RideSizes.appleTV.power.size == 166 && RideSizes.iPad.power.size == 124)
    // The tallest column fits the space the columns stand in.
    for sizes in [RideSizes.appleTV, RideSizes.iPad] {
        let tallest = Double(sizes.profileBlocks) * (sizes.profileBlock + sizes.profileBlockGap) - sizes.profileBlockGap
        #expect(tallest <= sizes.profileHeight)
        #expect(tallest > sizes.profileHeight - sizes.profileBlock - sizes.profileBlockGap)
    }
}

@Test func theCameraWidensAndClosesWithSpeed() {
    #expect(RideCamera.rush(speed: 20) == 0)
    #expect(RideCamera.rush(speed: 28) == 0)
    #expect(abs(RideCamera.rush(speed: 44) - 0.5) < 1e-6)
    #expect(RideCamera.rush(speed: 60) == 1)
    #expect(RideCamera.rush(speed: 80) == 1)
    let fast = RideCamera.appleTV.at(speed: 60)
    #expect(fast.fieldOfView == 59)
    #expect(abs(fast.back - 4.35) < 1e-6)
    #expect(RideCamera.appleTV.at(speed: 20) == RideCamera.appleTV)
    #expect(RideCamera.appleTV.position == SIMD3(1.2, 2.15, 4.9))
    #expect(RideCamera.appleTV.target == SIMD3(-1.35, 0.3, -6))
    #expect(RideCamera.touchViews.map(\.name) == ["Close view", "Low view", "High view"])
    let half = RideCamera.close.towards(.high, by: 0.5)
    #expect(abs(half.up - 3.675) < 1e-6 && half.fieldOfView == 49)
}
