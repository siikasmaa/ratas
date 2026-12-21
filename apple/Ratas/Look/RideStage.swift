import RatasKit
import SwiftUI

// What every ride screen is made of: the world, and over it the panels of one artboard.
// See "The look" in docs/cycling-app.md.
//
// The panels are laid out at the artboard's sizes and scaled to the screen as one. That is a stand-in
// for a layout of its own on a screen that is not the artboard's, which the canvas does not draw yet.

struct RideStage<Panels: View>: View {
    /// The size of the artboard the panels are laid out for.
    var artboard: LookPoint
    var ride: WorldRide
    var camera: RideCamera
    var theme = WorldTheme.lake
    var pose = RiderPose.seated
    var start = World.rideStart
    var pacer = false
    /// The panels, which get the whole artboard and place themselves in it.
    @ViewBuilder var panels: Panels

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { geometry in
            let fit = min(geometry.size.width / CGFloat(artboard.x), geometry.size.height / CGFloat(artboard.y))
            let scale = max(fit, 0.01)
            ZStack {
                RideWorldView(ride: ride, camera: camera, theme: theme, pose: pose, start: start, pacer: pacer)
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
    }
}
