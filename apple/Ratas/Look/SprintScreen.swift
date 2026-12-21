import Observation
import RatasKit
import SwiftUI

// The sprint, as drawn on the canvas for the Apple TV: the dusk world, with the power and its
// tower down the whole left side, the seconds left at the top right and the speed at the bottom right.
// What the panels say comes from RatasKit's SprintReadout, and every size from SprintSizes.
// See "A sprint." under "On each screen" in docs/cycling-app.md.
//
// There is no ride yet, so a demo sprint feeds the screen. The iPad has no artboard of a sprint,
// and gets this one, scaled by RideStage. What is not drawn on the canvas and is stood in for here:
// on a screen taller than the artboard the power panel still runs down the whole side, and the
// room that is over lies between the number and the tower. And a way to leave: the Menu button on
// the Apple TV, and a button at the top on the iPad.

/// The demo sprint, for the screen to read.
@MainActor
@Observable
final class SprintDemo {
    private(set) var sprint = DemoSprint()

    /// Sprints until the screen goes away.
    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            sprint.tick()
        }
    }
}

/// The colours of a panel over the dusk world, as SwiftUI's.
private enum SprintLook {
    static let panel = Color(SprintColor.panel, opacity: SprintColor.panelOpacity)
    static let quiet = Color(SprintColor.quiet)
}

struct SprintScreen: View {
    @State private var demo = SprintDemo()
    #if !os(tvOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    private let sizes = SprintSizes.appleTV

    var body: some View {
        RideStage(
            artboard: sizes.artboard, ride: demo.sprint.world, camera: .sprint, theme: .dusk, pose: .sprinting,
            start: DemoSprint.start
        ) {
            panels
        }
        .task { await demo.run() }
    }

    private var panels: some View {
        let says = SprintReadout(demo.sprint.state)
        return ZStack {
            SprintPowerPanel(says: says, sizes: sizes)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            SprintIntervalPanel(says: says, sizes: sizes)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            SprintSpeedPanel(says: says, sizes: sizes)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            #if !os(tvOS)
            // Not on the canvas, which shows no way to end a ride yet. The stage hides the bar that would lead back.
            Button { dismiss() } label: {
                Text("End ride").words(TouchSizes.buttonText)
            }
            .buttonStyle(LookButtonStyle())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            #endif
        }
        .padding(.horizontal, CGFloat(sizes.margin.x))
        .padding(.vertical, CGFloat(sizes.margin.y))
    }
}

/// The watts, and under them a tower of blocks lit up to the power.
struct SprintPowerPanel: View {
    var says: SprintReadout
    var sizes: SprintSizes

    var body: some View {
        PanelBox(padding: sizes.powerPadding, width: sizes.powerWidth, fill: SprintLook.panel) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: CGFloat(sizes.powerRowGap)) {
                    HStack {
                        Text("Power").words(sizes.label, color: SprintLook.quiet)
                        Spacer(minLength: 0)
                        SprintChip(zone: says.zone, sizes: sizes)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: CGFloat(sizes.powerUnitGap)) {
                        Text(says.power).number(sizes.power)
                        Text("W").words(sizes.powerUnit, color: SprintLook.quiet)
                    }
                    // The row is as tall as the number's line, whatever the unit beside it would ask for.
                    .frame(height: CGFloat(sizes.power.line ?? sizes.power.size), alignment: .top)
                }
                // The number stays at the top of the panel and the tower at its foot.
                Spacer(minLength: 0)
                SprintTowerView(says: says, sizes: sizes)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The zone, as a small label: dark words on the zone's colour.
struct SprintChip: View {
    var zone: PowerZone
    var sizes: SprintSizes

    var body: some View {
        Text(zone.name)
            .words(sizes.chip, weight: 700, color: Color(SprintColor.chipText))
            .padding(.horizontal, CGFloat(sizes.chipPadding.x))
            .padding(.vertical, CGFloat(sizes.chipPadding.y))
            .background(Color(zone.color), in: Stepped(corners: .chip))
    }
}

/// 14 blocks of 50 W, lit from the foot up to the power, with a white line across at each mark.
struct SprintTowerView: View {
    var says: SprintReadout
    var sizes: SprintSizes

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            VStack(spacing: CGFloat(sizes.towerGap)) {
                // The readout counts the blocks from the foot, and a column is laid out from its top.
                ForEach(0..<says.blocks.count, id: \.self) { row in
                    LookBlock(color: color(of: says.blocks[says.blocks.count - 1 - row]), edge: sizes.towerEdge)
                }
            }
            .frame(width: CGFloat(sizes.towerBlockWidth))
            ForEach(0..<says.marks.count, id: \.self) { index in
                SprintMarkView(mark: says.marks[index], place: places[index], sizes: sizes)
            }
        }
        .frame(height: CGFloat(sizes.towerHeight))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(says.tower)
    }

    /// Where each mark is drawn. There is one place for every mark.
    private var places: [SprintMarkPlace] {
        sizes.places(of: says.marks)
    }

    private func color(of block: Grade?) -> Color {
        block.map { Color($0.color) } ?? Color.white.opacity(SprintColor.unlitOpacity)
    }
}

/// A mark on the tower: a white line from the tower's left edge, with the watts and a name beside it.
/// Both are placed up from the foot of the tower.
struct SprintMarkView: View {
    var mark: SprintMark
    var place: SprintMarkPlace
    var sizes: SprintSizes

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Rectangle()
                .fill(Color.white)
                .frame(width: CGFloat(sizes.markWidth), height: CGFloat(sizes.markThickness))
                .offset(y: -CGFloat(place.line))
            VStack(alignment: .leading, spacing: 0) {
                Text(mark.figure)
                    .words(sizes.markFigure.size)
                    .frame(height: CGFloat(sizes.markFigure.line ?? sizes.markFigure.size))
                Text(mark.name)
                    .words(sizes.markName.size, color: SprintLook.quiet)
                    .frame(height: CGFloat(sizes.markName.line ?? sizes.markName.size))
            }
            .offset(x: CGFloat(sizes.markLabelLeft), y: -CGFloat(place.label))
        }
    }
}

/// Which sprint this is, and the seconds left of it.
struct SprintIntervalPanel: View {
    var says: SprintReadout
    var sizes: SprintSizes

    var body: some View {
        PanelBox(padding: sizes.intervalPadding, width: sizes.intervalWidth, fill: SprintLook.panel) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.intervalRowGap)) {
                Text(says.title).words(sizes.label, color: SprintLook.quiet)
                Text(says.left).number(sizes.timeLeft)
                Text(says.leftLine).words(sizes.timeLeftLine)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The speed, with how much the sprint has added to it.
struct SprintSpeedPanel: View {
    var says: SprintReadout
    var sizes: SprintSizes

    var body: some View {
        PanelBox(padding: sizes.speedPadding, width: sizes.speedWidth, fill: SprintLook.panel) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.speedRowGap)) {
                HStack {
                    Text("Speed").words(sizes.label, color: SprintLook.quiet)
                    Spacer(minLength: 0)
                    if let gain = says.gain {
                        Text(gain).words(sizes.label)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: CGFloat(sizes.speedUnitGap)) {
                    Text(says.speed).number(sizes.speed)
                    Text("km/h").words(sizes.speedUnit, color: SprintLook.quiet)
                }
                .frame(height: CGFloat(sizes.speed.line ?? sizes.speed.size), alignment: .top)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
