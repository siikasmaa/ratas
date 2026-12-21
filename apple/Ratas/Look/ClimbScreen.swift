import Observation
import RatasKit
import SwiftUI

// A climb, as drawn on the canvas for the Apple TV: the alpine world, with power and the body on
// the left, the gradient in white and the speed on the right, and the climb along the bottom.
// What the panels say comes from RatasKit's ClimbReadout and every size from ClimbSizes.
// See "A climb." under "On each screen" in docs/cycling-app.md.
//
// There is no ride up a climb yet, so a demo feeds the screen. The canvas has no climb for the
// iPad, which gets this artboard scaled by RideStage. What is not drawn on the canvas and is stood
// in for here is a way to leave: the Menu button on the Apple TV, and a button at the top on the iPad.

/// The demo climb, for the screen to read.
@MainActor
@Observable
final class ClimbDemo {
    private(set) var ride = DemoClimb()

    /// Rides until the screen goes away.
    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            ride.tick()
        }
    }
}

struct ClimbScreen: View {
    @State private var demo = ClimbDemo()
    #if !os(tvOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    private let sizes = ClimbSizes.appleTV

    var body: some View {
        RideStage(
            artboard: sizes.ride.artboard, ride: demo.ride.world, camera: .climb, theme: .alpine,
            pose: .climbing, start: DemoClimb.start
        ) {
            panels
        }
        .task { await demo.run() }
    }

    private var panels: some View {
        let state = demo.ride.state
        let says = WorkoutRideReadout(state)
        let climb = ClimbReadout(
            demo.ride.climb, at: demo.ride.position, speed: state.speed, most: sizes.profileBlocks)
        return ZStack {
            VStack(spacing: CGFloat(sizes.ride.panelGap)) {
                PowerPanel(says: says, sizes: sizes.ride)
                BodyPanel(says: says, sizes: sizes.ride)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(spacing: CGFloat(sizes.ride.panelGap)) {
                ClimbGradientPanel(says: climb, sizes: sizes)
                ClimbSpeedPanel(speed: says.speed, climbing: climb.climbing, sizes: sizes.ride)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            #if !os(tvOS)
            // Not on the canvas, which shows no way to end a ride yet.
            Button { dismiss() } label: {
                Text("End ride").words(TouchSizes.buttonText)
            }
            .buttonStyle(LookButtonStyle())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            #endif
            ClimbBar(says: climb, sizes: sizes)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding(.horizontal, CGFloat(sizes.ride.margin.x))
        .padding(.vertical, CGFloat(sizes.ride.margin.y))
    }
}

/// The gradient, in the white panel that leads the climb, with the steepest part still ahead under it.
struct ClimbGradientPanel: View {
    var says: ClimbReadout
    var sizes: ClimbSizes

    var body: some View {
        let quiet = Color(LookColor.quietOnWhite)
        PanelBox(padding: sizes.ride.leadPadding, width: sizes.ride.panelWidth, fill: Color.white) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.ride.leadRowGap)) {
                Text("Gradient").words(sizes.ride.label, color: quiet)
                HStack(alignment: .firstTextBaseline, spacing: CGFloat(sizes.gradientUnitGap)) {
                    Text(says.gradient).number(sizes.gradient, color: .ink)
                    Text(verbatim: "%").words(sizes.gradientUnit, color: quiet)
                }
                // The row is as tall as the number's line, whatever the unit beside it would ask for.
                .frame(height: CGFloat(sizes.gradient.line ?? sizes.gradient.size), alignment: .top)
                Text(says.ahead).words(sizes.ride.secondLine, color: .ink)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The speed, with the rate of climbing under it.
struct ClimbSpeedPanel: View {
    var speed: String
    var climbing: String
    var sizes: RideSizes

    var body: some View {
        PanelBox(padding: sizes.secondPadding, width: sizes.panelWidth) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.secondRowGap)) {
                Text("Speed").words(sizes.label, color: .quiet)
                HStack(alignment: .firstTextBaseline, spacing: CGFloat(sizes.unitGap)) {
                    Text(speed).number(sizes.speed)
                    Text("km/h").words(sizes.speedUnit, color: .quiet)
                }
                .frame(height: CGFloat(sizes.speed.line ?? sizes.speed.size), alignment: .top)
                Text(climbing).words(sizes.secondLine)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The bar along the bottom: the climb's name with what is left of it, and its profile by kilometre.
struct ClimbBar: View {
    var says: ClimbReadout
    var sizes: ClimbSizes

    var body: some View {
        HStack(spacing: CGFloat(sizes.barGap)) {
            VStack(alignment: .leading, spacing: CGFloat(sizes.nameRowGap)) {
                Text(says.name)
                    .words(sizes.name.size, weight: 700)
                    .frame(height: CGFloat(sizes.name.line ?? sizes.name.size))
                Text(says.toTheTop)
                    .words(sizes.distance.size)
                    .frame(height: CGFloat(sizes.distance.line ?? sizes.distance.size))
                Text(says.up)
                    .words(sizes.height.size, color: .quiet)
                    .frame(height: CGFloat(sizes.height.line ?? sizes.height.size))
            }
            .frame(width: CGFloat(sizes.nameWidth), alignment: .leading)
            .accessibilityElement(children: .combine)
            ClimbProfileView(kilometres: says.kilometres, label: says.profile, sizes: sizes)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, CGFloat(sizes.ride.barPadding.sides))
        .frame(height: CGFloat(sizes.barHeight))
        .frame(maxWidth: .infinity)
        .background(Color(LookColor.ground, opacity: LookColor.barOpacity), in: Stepped())
    }
}

/// The climb by kilometre: each one's gradient over six columns of blocks that rise with the road.
struct ClimbProfileView: View {
    var kilometres: [ClimbKilometre]
    /// The profile in words, for a rider who has it read out.
    var label: String
    var sizes: ClimbSizes

    var body: some View {
        HStack(alignment: .bottom, spacing: CGFloat(sizes.kilometreGap)) {
            ForEach(kilometres.indices, id: \.self) { index in
                drawn(kilometres[index])
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(sizes.profileHeight), alignment: .bottom)
        // The canvas has the profile as one picture with a sentence for it.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }

    /// A kilometre: its figure stands on its tallest column.
    private func drawn(_ kilometre: ClimbKilometre) -> some View {
        VStack(alignment: .leading, spacing: CGFloat(sizes.figureGap)) {
            Text(kilometre.figure)
                .words(sizes.figure.size, color: Color(kilometre.ink))
                .frame(height: CGFloat(sizes.figure.line ?? sizes.figure.size))
            HStack(alignment: .bottom, spacing: CGFloat(sizes.columnGap)) {
                ForEach(kilometre.columns.indices, id: \.self) { index in
                    let column = kilometre.columns[index]
                    ClimbBlocks(blocks: column.blocks, block: sizes.block, gap: sizes.blockGap)
                        .fill(Color(column.color, opacity: column.opacity))
                        .frame(height: CGFloat(sizes.columnHeight(blocks: column.blocks)))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A column of flat blocks, stacked from the bottom with gaps between them.
struct ClimbBlocks: Shape {
    var blocks: Int
    var block: Double
    var gap: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 0..<max(0, blocks) {
            let bottom = rect.maxY - CGFloat(Double(index) * (block + gap))
            path.addRect(CGRect(x: rect.minX, y: bottom - CGFloat(block), width: rect.width, height: CGFloat(block)))
        }
        return path
    }
}
