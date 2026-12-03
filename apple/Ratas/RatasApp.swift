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
                bike
                trainerApp
                ForEach(1...4, id: \.self) { channel in
                    Section("D-Fly channel \(channel)") {
                        ForEach(RatasKit.Gesture.allCases, id: \.self) { gesture in
                            actionPicker(Press(channel: channel, gesture: gesture))
                        }
                    }
                }
                Section {
                    LabeledContent("Last press", value: bridge.lastPress.map { "Channel \($0.channel), \($0.gesture.title.lowercased())" } ?? "None")
                    LabeledContent("Last report", value: bridge.lastReport.map { String(format: "%02x", $0) }.joined(separator: " "))
                        .monospaced()
                } footer: {
                    Text("Set the paddles to D-Fly channels in E-TUBE PROJECT first, and set them back before riding outside.")
                }
            }
            .navigationTitle("Ratas")
        }
    }

    @ViewBuilder private var bike: some View {
        Section("Di2") {
            switch bridge.di2State {
            case .bluetoothOff:
                Text("Bluetooth is off")
            case .unauthorized:
                Text("Allow Bluetooth for Ratas in Settings")
            case .connected:
                LabeledContent(bridge.bikeName ?? "Di2", value: bridge.battery.map { "\($0) %" } ?? "Connected")
            case .connecting:
                LabeledContent(bridge.bikeName ?? "Di2") { ProgressView() }
                Text("Press a shifter to wake the bike.").foregroundStyle(.secondary)
            case .scanning:
                if bridge.bikes.isEmpty {
                    LabeledContent("Searching") { ProgressView() }
                    Text("Close E-TUBE PROJECT and press a shifter to wake the bike.").foregroundStyle(.secondary)
                }
                ForEach(bridge.bikes) { found in
                    Button(found.name) { bridge.connect(found) }
                }
            case .idle:
                Button("Find my Di2") { bridge.scan() }
            }
            if bridge.hasSavedBike {
                Button("Forget this bike", role: .destructive) { bridge.forgetBike() }
            }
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

    private func actionPicker(_ press: Press) -> some View {
        let current = bridge.mapping.actions[press]
        return Picker(press.gesture.title, selection: Binding(
            get: { bridge.mapping.actions[press] },
            set: { bridge.mapping.actions[press] = $0 }
        )) {
            Text("Nothing").tag(ObcButton?.none)
            // The current choice stays listed even when the connected app does not take it.
            ForEach(ObcButton.allCases.filter { bridge.takes($0) || $0 == current }, id: \.self) { button in
                Text(button.title).tag(ObcButton?.some(button))
            }
        }
    }
}

private extension RatasKit.Gesture {
    var title: String {
        switch self {
        case .short: "Press"
        case .long: "Long press"
        case .double: "Double press"
        }
    }
}
