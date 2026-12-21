import Observation
import RatasKit
import SwiftUI

// The workout ride, as drawn on the canvas: the world, with the panels over it along its edges.
// The Apple TV gets the threshold artboard and everything else the iPad's ride with touch controls.
// See "The look" in docs/cycling-app.md.
//
// There is no ride yet, so a demo ride feeds the screen. What is not drawn on the canvas and is
// stood in for here: how the layout fits a screen that is not the artboard's (it is scaled), and
// a way to leave (the Menu button on the Apple TV, and a button under the Paused notice on the iPad).

/// The demo ride and what the buttons have set, for the screen to read.
@MainActor
@Observable
final class RideDemo {
    private(set) var ride: DemoRide
    var statsShown = true
    private(set) var viewIndex = 0

    init() {
        #if os(tvOS)
        // The Apple TV artboard opens 34:46 into the workout, 14 seconds before a step ends.
        ride = DemoRide(elapsed: 2086, distance: 19_400, energy: 411)
        #else
        ride = DemoRide()
        #endif
    }

    var camera: RideCamera {
        #if os(tvOS)
        return .appleTV
        #else
        return RideCamera.touchViews[viewIndex]
        #endif
    }

    /// Rides until the screen goes away.
    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            ride.tick()
        }
    }

    func changeIntensity(up: Bool) { ride.changeIntensity(up: up) }
    func skip() { ride.skip() }
    func togglePause() { ride.pause(!ride.state.paused) }
    func nextView() { viewIndex = (viewIndex + 1) % RideCamera.touchViews.count }
}

struct RideScreen: View {
    @State private var demo = RideDemo()
    @Environment(\.dismiss) private var dismiss

    #if os(tvOS)
    private let sizes = RideSizes.appleTV
    #else
    private let sizes = RideSizes.iPad
    #endif

    var body: some View {
        GeometryReader { geometry in
            // The panels are laid out at the artboard's sizes and scaled to the screen as one.
            let fit = min(geometry.size.width / CGFloat(sizes.artboard.x), geometry.size.height / CGFloat(sizes.artboard.y))
            let scale = max(fit, 0.01)
            ZStack {
                RideWorldView(ride: demo.ride.state, camera: demo.camera)
                panels
                    .frame(width: geometry.size.width / scale, height: geometry.size.height / scale)
                    .scaleEffect(scale)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .background(Color.ink)
        .ignoresSafeArea()
        .toolbar(.hidden, for: .navigationBar)
        #if os(tvOS)
        // Nothing on the screen takes focus, so the screen itself does, for the Menu button to leave by.
        .focusable()
        .focusEffectDisabled()
        .onExitCommand { dismiss() }
        #endif
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
        .task { await demo.run() }
    }

    private var panels: some View {
        let state = demo.ride.state
        let says = WorkoutRideReadout(state)
        let columns = state.workout.map {
            ProfileColumn.columns(
                of: $0, elapsed: state.elapsed, intensity: state.intensity, ftp: state.ftp, most: sizes.profileBlocks)
        } ?? []
        return ZStack {
            #if os(tvOS)
            // The label over the pacer, where the artboard has it. It does not follow the pacer yet.
            Text(verbatim: "Pacer, \(Int(RiderPacer.threshold.ahead)) m ahead").words(26)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color(LookColor.pacerLabel), in: Stepped(corners: .chip))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .offset(x: 1000 - CGFloat(sizes.margin.x), y: 312 - CGFloat(sizes.margin.y))
            #endif
            if demo.statsShown {
                VStack(spacing: CGFloat(sizes.panelGap)) {
                    PowerPanel(says: says, sizes: sizes)
                    SpeedPanel(says: says, sizes: sizes, showsGrade: isTV)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                VStack(spacing: CGFloat(sizes.panelGap)) {
                    StepPanel(says: says, sizes: sizes)
                    BodyPanel(says: says, sizes: sizes)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if state.paused {
                VStack(spacing: CGFloat(sizes.panelGap)) {
                    PausedNotice()
                    #if !os(tvOS)
                    // Not on the canvas, which shows no way to end a ride yet.
                    Button { dismiss() } label: {
                        Text("End ride").words(TouchSizes.buttonText)
                    }
                    .buttonStyle(LookButtonStyle())
                    #endif
                }
                .padding(.top, CGFloat(TouchSizes.noticeTop - sizes.margin.y))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            bar(says, columns)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding(.horizontal, CGFloat(sizes.margin.x))
        .padding(.vertical, CGFloat(sizes.margin.y))
    }

    /// The bar along the bottom: the workout, and on the iPad the buttons under it.
    @ViewBuilder private func bar(_ says: WorkoutRideReadout, _ columns: [ProfileColumn]) -> some View {
        #if os(tvOS)
        WorkoutRow(says: says, columns: columns, sizes: sizes, showsEnergy: true)
            .padding(.horizontal, CGFloat(sizes.barPadding.sides))
            .frame(height: CGFloat(sizes.barHeight ?? 124))
            .frame(maxWidth: .infinity)
            .background(Color.panel, in: Stepped())
        #else
        VStack(spacing: CGFloat(sizes.barRowGap)) {
            WorkoutRow(says: says, columns: columns, sizes: sizes, showsEnergy: false)
            TouchControls(
                says: says, paused: demo.ride.state.paused, statsShown: demo.statsShown, view: demo.camera.name,
                easier: { demo.changeIntensity(up: false) }, harder: { demo.changeIntensity(up: true) },
                toggleStats: { demo.statsShown.toggle() }, nextView: { demo.nextView() },
                skip: { demo.skip() }, pause: { demo.togglePause() })
        }
        .padding(EdgeInsets(
            top: CGFloat(sizes.barPadding.top), leading: CGFloat(sizes.barPadding.sides),
            bottom: CGFloat(sizes.barPadding.bottom), trailing: CGFloat(sizes.barPadding.sides)))
        .frame(maxWidth: .infinity)
        .background(Color(LookColor.ground, opacity: LookColor.barOpacity), in: Stepped())
        #endif
    }

    private var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }
}
