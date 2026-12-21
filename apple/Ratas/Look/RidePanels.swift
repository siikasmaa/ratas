import RatasKit
import SwiftUI

// The panels of a workout ride, as drawn on the canvas for the Apple TV and the iPad.
// What each says comes from RatasKit's WorkoutRideReadout, and every size from RideSizes.
// See "On each screen" in docs/cycling-app.md.

/// The watts, the zone, and a gauge with a frame around the target.
struct PowerPanel: View {
    var says: WorkoutRideReadout
    var sizes: RideSizes

    var body: some View {
        PanelBox(padding: sizes.leadPadding, width: sizes.panelWidth) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.leadRowGap)) {
                HStack {
                    Text("Power").words(sizes.label, color: .quiet)
                    Spacer(minLength: 0)
                    ZoneChip(zone: says.zone, sizes: sizes)
                }
                HStack(alignment: .firstTextBaseline, spacing: CGFloat(sizes.unitGap)) {
                    Text(says.power).number(sizes.power)
                    Text("W").words(sizes.powerUnit, color: .quiet)
                }
                // The row is as tall as the number's line, whatever the unit beside it would ask for.
                .frame(height: CGFloat(sizes.power.line ?? sizes.power.size), alignment: .top)
                PowerGaugeView(lit: says.lit, target: says.target, zone: Color(says.zone.color), sizes: sizes)
                HStack {
                    if let target = says.target {
                        Text(verbatim: "Target \(target) W").words(sizes.secondLine)
                    }
                    Spacer(minLength: 0)
                    Text(says.cue.text).words(sizes.secondLine, color: Color(says.zone.color))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 20 blocks of 20 W, lit in the zone's colour up to the power, with a white frame around the target.
struct PowerGaugeView: View {
    var lit: Int
    var target: Int?
    var zone: Color
    var sizes: RideSizes

    var body: some View {
        HStack(spacing: CGFloat(sizes.gaugeGap)) {
            ForEach(0..<PowerGauge.blocks, id: \.self) { block in
                LookBlock(color: block < lit ? zone : Color.white.opacity(LookColor.unlitOpacity), edge: sizes.gaugeEdge)
                    .frame(height: CGFloat(sizes.gaugeBlock))
            }
        }
        .padding(.vertical, CGFloat(sizes.gaugeRise))
        .overlay(alignment: .leading) {
            if let target {
                GeometryReader { geometry in
                    let frame = PowerGauge.frame(target: target)
                    Rectangle()
                        .strokeBorder(Color.white, lineWidth: CGFloat(sizes.targetFrame))
                        .frame(width: geometry.size.width * CGFloat(frame.width))
                        .offset(x: geometry.size.width * CGFloat(frame.start))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The speed, with the grade under it on the Apple TV.
struct SpeedPanel: View {
    var says: WorkoutRideReadout
    var sizes: RideSizes
    var showsGrade: Bool

    var body: some View {
        PanelBox(padding: sizes.secondPadding, width: sizes.panelWidth) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.secondRowGap)) {
                Text("Speed").words(sizes.label, color: .quiet)
                HStack(alignment: .firstTextBaseline, spacing: CGFloat(sizes.unitGap)) {
                    Text(says.speed).number(sizes.speed)
                    Text("km/h").words(sizes.speedUnit, color: .quiet)
                }
                .frame(height: CGFloat(sizes.speed.line ?? sizes.speed.size), alignment: .top)
                if showsGrade, let grade = says.grade {
                    HStack(spacing: CGFloat(sizes.unitGap)) {
                        GradeMark().fill(Color(PowerZone.two.color)).frame(width: 46, height: 26)
                        Text(grade).words(sizes.secondLine)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Four steps going up, beside the grade.
struct GradeMark: Shape {
    func path(in rect: CGRect) -> Path {
        // The canvas's mark, drawn in a box 46 by 26.
        let points: [(CGFloat, CGFloat)] = [
            (0, 26), (0, 20), (12, 20), (12, 14), (24, 14), (24, 8), (36, 8), (36, 2), (46, 2), (46, 26),
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let at = CGPoint(x: rect.minX + point.0 / 46 * rect.width, y: rect.minY + point.1 / 26 * rect.height)
            if index == 0 { path.move(to: at) } else { path.addLine(to: at) }
        }
        path.closeSubpath()
        return path
    }
}

/// The step: its name, the time left, and what comes next.
struct StepPanel: View {
    var says: WorkoutRideReadout
    var sizes: RideSizes

    var body: some View {
        PanelBox(padding: sizes.leadPadding, width: sizes.panelWidth) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.leadRowGap)) {
                Text(says.step).words(sizes.label, color: .quiet)
                Text(says.left).number(sizes.timeLeft)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: CGFloat(sizes.nextGap)) {
                        LookBlock(
                            color: says.nextZone.map { Color($0.color) } ?? .white, edge: sizes.gaugeEdge,
                            edgeOpacity: LookColor.swatchEdgeOpacity
                        )
                        .frame(width: CGFloat(sizes.nextSwatch), height: CGFloat(sizes.nextSwatch))
                        // The Apple TV gives the next step's length and power on a line of its own.
                        Text(sizes.nextInfo == nil ? says.next : says.nextShort).words(sizes.nextLine)
                    }
                    if let size = sizes.nextInfo {
                        Text(says.nextInfo)
                            .words(size, color: .quiet)
                            .padding(.leading, CGFloat(sizes.nextSwatch + sizes.nextGap))
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Heart rate and cadence, side by side.
struct BodyPanel: View {
    var says: WorkoutRideReadout
    var sizes: RideSizes

    var body: some View {
        PanelBox(padding: sizes.secondPadding, width: sizes.panelWidth) {
            HStack(alignment: .top, spacing: CGFloat(sizes.bodyGap)) {
                figure("Heart rate", says.heartRate, unit: "bpm")
                figure("Cadence", says.cadence, unit: "rpm")
            }
        }
    }

    private func figure(_ label: String, _ value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: CGFloat(sizes.secondRowGap)) {
            Text(label).words(sizes.label, color: .quiet)
            Text(value).number(sizes.body)
            if let size = sizes.bodyUnit {
                Text(unit).words(size, color: .quiet)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value) \(unit)")
    }
}

/// A column of blocks for every minute of the workout.
struct WorkoutProfile: View {
    var columns: [ProfileColumn]
    var sizes: RideSizes

    var body: some View {
        Canvas { context, size in
            guard !columns.isEmpty else { return }
            let gap = sizes.profileColumnGap
            let width = (Double(size.width) - gap * Double(columns.count - 1)) / Double(columns.count)
            let pitch = sizes.profileBlock + sizes.profileBlockGap
            for (index, column) in columns.enumerated() {
                let color: Color
                switch column.time {
                case .now: color = .white
                case .ridden: color = Color(column.zone.color)
                case .toCome: color = Color(column.zone.color, opacity: LookColor.toComeOpacity)
                }
                for block in 0..<column.blocks {
                    let box = CGRect(
                        x: Double(index) * (width + gap), y: Double(size.height) - Double(block) * pitch - sizes.profileBlock,
                        width: width, height: sizes.profileBlock)
                    context.fill(Path(box), with: .color(color))
                }
            }
        }
        .frame(height: CGFloat(sizes.profileHeight))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Workout profile, \(columns.count) minutes")
    }
}

/// A small figure over its name, as the distance and the energy are.
struct NamedFigure: View {
    var value: String
    var name: String
    var sizes: RideSizes

    var body: some View {
        VStack(alignment: .leading, spacing: sizes.barHeight == nil ? 0 : 4) {
            Text(value).words(sizes.workoutName, weight: 700)
            Text(name).words(sizes.workoutLine, color: .quiet)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The workout's row of the bar along the bottom: its name, its minutes, and the distance.
struct WorkoutRow: View {
    var says: WorkoutRideReadout
    var columns: [ProfileColumn]
    var sizes: RideSizes
    var showsEnergy: Bool

    var body: some View {
        HStack(spacing: CGFloat(sizes.barGap)) {
            NamedFigure(value: says.workout, name: says.progress, sizes: sizes)
                .frame(width: CGFloat(sizes.workoutNameWidth), alignment: .leading)
            WorkoutProfile(columns: columns, sizes: sizes)
                .frame(maxWidth: .infinity)
            HStack {
                NamedFigure(value: says.distance, name: "Distance", sizes: sizes)
                if showsEnergy {
                    Spacer(minLength: 0)
                    NamedFigure(value: says.energy, name: "Energy", sizes: sizes)
                }
            }
            .frame(width: CGFloat(sizes.workoutFiguresWidth), alignment: .leading)
        }
    }
}

/// The white notice over a paused ride.
struct PausedNotice: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Paused")
                .words(TouchSizes.noticeTitle.size, weight: 700, color: .ink)
                .frame(height: CGFloat(TouchSizes.noticeTitle.line ?? TouchSizes.noticeTitle.size))
            Text("Start pedalling or tap Resume").words(TouchSizes.noticeLine, color: .ink)
        }
        .padding(.horizontal, CGFloat(TouchSizes.noticePadding.x))
        .padding(.vertical, CGFloat(TouchSizes.noticePadding.y))
        .frame(width: CGFloat(TouchSizes.noticeWidth))
        .background(Color.white, in: Stepped())
        .accessibilityElement(children: .combine)
    }
}

/// A button of the iPad's row: stepped, grey-blue, or white when it is the main one.
struct LookButtonStyle: ButtonStyle {
    var main = false
    var width: Double?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, width == nil ? CGFloat(TouchSizes.buttonPadding) : 0)
            .frame(width: width.map { CGFloat($0) }, height: CGFloat(TouchSizes.buttonHeight))
            .background(main ? Color.white : Color(LookColor.button), in: Stepped(corners: .chip))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The iPad's row of buttons under the workout.
struct TouchControls: View {
    var says: WorkoutRideReadout
    var paused: Bool
    var statsShown: Bool
    var view: String
    var easier: @MainActor () -> Void
    var harder: @MainActor () -> Void
    var toggleStats: @MainActor () -> Void
    var nextView: @MainActor () -> Void
    var skip: @MainActor () -> Void
    var pause: @MainActor () -> Void

    var body: some View {
        HStack(spacing: CGFloat(TouchSizes.buttonGap)) {
            Button(action: easier) {
                Rectangle().fill(Color.white).frame(width: 20, height: 6)
            }
            .buttonStyle(LookButtonStyle(width: TouchSizes.stepButtonWidth))
            .accessibilityLabel("Lower intensity")

            VStack(spacing: 0) {
                Text(says.intensity)
                    .words(TouchSizes.intensityNumber.size, weight: 700)
                    .frame(height: CGFloat(TouchSizes.intensityNumber.line ?? TouchSizes.intensityNumber.size))
                Text("Intensity")
                    .words(TouchSizes.intensityLabel.size, color: .quiet)
                    .frame(height: CGFloat(TouchSizes.intensityLabel.line ?? TouchSizes.intensityLabel.size))
            }
            .frame(width: CGFloat(TouchSizes.intensityWidth))
            .accessibilityElement(children: .combine)

            Button(action: harder) {
                ZStack {
                    Rectangle().fill(Color.white).frame(width: 20, height: 6)
                    Rectangle().fill(Color.white).frame(width: 6, height: 20)
                }
            }
            .buttonStyle(LookButtonStyle(width: TouchSizes.stepButtonWidth))
            .accessibilityLabel("Raise intensity")

            Spacer(minLength: 0)

            Button(action: toggleStats) {
                Text(statsShown ? "Hide stats" : "Show stats").words(TouchSizes.buttonText)
            }
            .buttonStyle(LookButtonStyle())
            Button(action: nextView) {
                Text(view).words(TouchSizes.buttonText)
            }
            .buttonStyle(LookButtonStyle())
            Button(action: skip) {
                Text("Skip interval").words(TouchSizes.buttonText)
            }
            .buttonStyle(LookButtonStyle())
            Button(action: pause) {
                Text(paused ? "Resume" : "Pause").words(TouchSizes.mainButtonText, weight: 700, color: .ink)
            }
            .buttonStyle(LookButtonStyle(main: true, width: TouchSizes.mainButtonWidth))
        }
    }
}
