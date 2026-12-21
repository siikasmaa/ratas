import RatasKit
import SwiftUI

@main
struct RatasApp: App {
    @State private var bridge = Bridge()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(bridge: bridge)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { bridge.start() }
                }
        }
    }
}

struct ContentView: View {
    @Bindable var bridge: Bridge

    var body: some View {
        NavigationStack {
            Form {
                trainerApp
                Section {
                    connection("left puck", .click(.left), wake: "Close Zwift and Zwift Companion and press a button on the puck.")
                    connection("right puck", .click(.right), wake: "Close Zwift and Zwift Companion and press a button on the puck.")
                    HStack(alignment: .top, spacing: 12) {
                        PuckView(side: .left, bridge: bridge)
                        PuckView(side: .right, bridge: bridge)
                    }
                    .topSeparatorHidden()
                } header: {
                    Text("Zwift Click")
                } footer: {
                    Text("Tap a button to choose what it does. Zwift locks the left puck: it works for about a day after the Zwift app has connected to it.")
                }
                Section {
                    connection("Di2", .di2, wake: "Close E-TUBE PROJECT and press a shifter to wake the bike.")
                    DflyView(bridge: bridge)
                        .topSeparatorHidden()
                } header: {
                    Text("Di2")
                } footer: {
                    Text("Set the paddles to D-Fly channels in E-TUBE PROJECT first, and set them back before riding outside.")
                }
                Section {
                    NavigationLink("Ride screen") { RideScreen() }
                    NavigationLink("Sprint screen") { SprintScreen() }
                    NavigationLink("Climb screen") { ClimbScreen() }
                } footer: {
                    Text("The rides as they are drawn, with a demo ride on each. They do not use the trainer.")
                }
                Section {
                    NavigationLink("Trainer bench") { TrainerSpikeView() }
                } footer: {
                    Text("For finding out what the trainer takes. It needs the trainer to itself, so not while riding in MyWhoosh.")
                }
                Section("Last reports") {
                    LabeledContent("Di2 press", value: bridge.lastPress.map { "Channel \($0.channel), \($0.gesture.title.lowercased())" } ?? "None")
                    LabeledContent("Di2", value: hex(.di2)).monospaced()
                    LabeledContent("Left puck", value: hex(.click(.left))).monospaced()
                    LabeledContent("Right puck", value: hex(.click(.right))).monospaced()
                }
            }
            .navigationTitle("Ratas")
        }
    }

    @ViewBuilder private func connection(_ title: String, _ source: Bridge.Source, wake: String) -> some View {
        let accessory = bridge.accessories[source] ?? .init()
        switch accessory.state {
        case .bluetoothOff:
            LabeledContent(title.capitalizedFirst, value: "Bluetooth is off")
        case .unauthorized:
            LabeledContent(title.capitalizedFirst, value: "Allow Bluetooth for Ratas in Settings")
        case .connected:
            LabeledContent(title.capitalizedFirst) {
                if accessory.stopped {
                    Label("Locked", systemImage: "lock.fill").foregroundStyle(.orange)
                } else {
                    Text(accessory.battery.map { "\($0) %" } ?? "Connected")
                }
            }
            if accessory.stopped {
                Text("Zwift has locked this puck. Connect it in the Zwift app once, close Zwift, and it works here for about a day.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        case .connecting:
            LabeledContent(title.capitalizedFirst) { ProgressView() }
            Text(wake).font(.footnote).foregroundStyle(.secondary)
        case .scanning:
            if accessory.found.isEmpty {
                LabeledContent("Searching for the \(title)") { ProgressView() }
                Text(wake).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(accessory.found) { found in
                Button("\(found.name), \(title)") { bridge.connect(found, source) }
            }
        case .idle:
            Button("Find my \(title)") { bridge.scan(source) }
        }
        if accessory.isSaved {
            Button("Forget this \(title)", role: .destructive) { bridge.forget(source) }
        }
    }

    @ViewBuilder private var trainerApp: some View {
        Section {
            if bridge.appConnected {
                LabeledContent("Connected", value: bridge.app.map { "\($0.id) \($0.version)" } ?? "")
            } else if bridge.listening {
                Text("Waiting for MyWhoosh")
            } else {
                Text(bridge.serverFailure ?? "Starting")
            }
            if bridge.appConnected {
                HStack {
                    Button("Shift down") { bridge.send(.shiftDown) }
                    Spacer()
                    Button("Shift up") { bridge.send(.shiftUp) }
                }
                .buttonStyle(.bordered)
            }
        } header: {
            Text("MyWhoosh")
        } footer: {
            if !bridge.appConnected {
                Text("In MyWhoosh, open the Connection screen, tap the OpenBikeControl icon, then Yes, and pick Ratas.")
            }
        }
    }

    private func hex(_ source: Bridge.Source) -> String {
        bridge.lastReports[source, default: []].map { String(format: "%02x", $0) }.joined(separator: " ")
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

private extension View {
    @ViewBuilder func topSeparatorHidden() -> some View {
        #if os(tvOS)
        self
        #else
        listRowSeparator(.hidden, edges: .top)
        #endif
    }
}
