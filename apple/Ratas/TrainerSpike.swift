import CoreBluetooth
import Observation
import RatasKit
import SwiftUI

// A bench for finding out what the trainer takes, before the ride is built on it. See docs/cycling-app.md.
// Everything sent and received goes into a log that can be shared.

@MainActor
@Observable
final class TrainerSpike {
    struct Line: Identifiable {
        var id: Int
        var text: String
    }

    struct Found: Identifiable {
        var id: UUID
        var name: String
    }

    private(set) var state = TrainerCentral.State.idle
    private(set) var found: [Found] = []
    private(set) var name = ""

    /// The same numbers can come three ways. They are kept apart to see which ways this trainer uses.
    private(set) var ftms: TrainerReading?
    private(set) var zwift: TrainerReading?
    private(set) var heartRateService: Int?

    private(set) var log: [Line] = []

    var watts = 150
    var grade = 0.0
    var ratio = 2.4

    @ObservationIgnored private let central = TrainerCentral()
    @ObservationIgnored private let started = Date()

    private static let ftmsControl = CBUUID(string: Ftms.controlPoint)
    private static let zwiftControl = CBUUID(string: Zwift.syncRx)

    init() {
        central.onChange = { [weak self] in self?.refresh() }
        central.onNote = { [weak self] in self?.note($0) }
        central.onValue = { [weak self] in self?.received($1, from: $0) }
        refresh()
    }

    var logText: String { log.map(\.text).joined(separator: "\n") }

    func scan() { central.scan() }
    func disconnect() { central.disconnect() }

    func connect(_ found: Found) {
        guard let peripheral = central.found.first(where: { $0.identifier == found.id }) else { return }
        central.connect(peripheral)
    }

    func sendFtms(_ bytes: [UInt8], _ what: String) { send(bytes, to: Self.ftmsControl, "FTMS \(what)") }
    func sendZwift(_ bytes: [UInt8], _ what: String) { send(bytes, to: Self.zwiftControl, "Zwift \(what)") }

    private func send(_ bytes: [UInt8], to uuid: CBUUID, _ what: String) {
        if central.write(bytes, to: uuid) {
            note("→ \(hex(bytes))  \(what)")
        } else {
            note("Not sent, the trainer has no \(uuid.uuidString): \(what)")
        }
    }

    private func received(_ bytes: [UInt8], from uuid: CBUUID) {
        var meaning = ""
        switch uuid {
        case CBUUID(string: Ftms.indoorBikeData):
            ftms = Ftms.reading(bytes)
            meaning = ftms.map(describe) ?? "not understood"
        case Self.ftmsControl:
            meaning = Ftms.response(bytes).map { "answer to \(String(format: "%02x", $0.command)): \($0.succeeded ? "done" : "refused, code \($0.result)")" } ?? ""
        case CBUUID(string: HeartRate.measurement):
            heartRateService = HeartRate.beats(bytes)
            meaning = heartRateService.map { "\($0) bpm" } ?? ""
        case CBUUID(string: Zwift.asyncReports):
            if let reading = ZwiftTrainer.reading(bytes) {
                zwift = reading
                meaning = describe(reading)
            }
        default:
            // The greeting comes back as it was sent.
            if bytes.starts(with: ZwiftTrainer.greeting) { meaning = "greeted" }
        }
        note("← \(short(uuid))  \(hex(bytes))  \(meaning)")
    }

    private func refresh() {
        state = central.state
        found = central.found.map { Found(id: $0.identifier, name: $0.name ?? "Trainer") }
        name = central.name ?? "Trainer"
        if state != .connected {
            ftms = nil
            zwift = nil
            heartRateService = nil
        }
    }

    private func note(_ text: String) {
        let time = String(format: "%7.2f", Date().timeIntervalSince(started))
        log.append(Line(id: (log.last?.id ?? 0) + 1, text: "\(time)  \(text)"))
    }

    private func describe(_ reading: TrainerReading) -> String {
        [
            reading.power.map { "\($0) W" },
            reading.cadence.map { "\(Int($0)) rpm" },
            reading.speed.map { String(format: "%.1f km/h", $0) },
            reading.heartRate.map { "\($0) bpm" },
        ].compactMap(\.self).joined(separator: ", ")
    }

    private func short(_ uuid: CBUUID) -> String {
        let text = uuid.uuidString
        return text.count > 8 ? String(text.prefix(8)) : text
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }
}

struct TrainerSpikeView: View {
    @State private var spike = TrainerSpike()

    var body: some View {
        Form {
            connection
            if spike.state == .connected {
                readings
                values
                ftms
                zwift
            }
            log
        }
        .navigationTitle("Trainer")
    }

    @ViewBuilder private var connection: some View {
        Section {
            switch spike.state {
            case .bluetoothOff:
                Text("Bluetooth is off")
            case .unauthorized:
                Text("Allow Bluetooth for Ratas in Settings")
            case .idle:
                Button("Find my trainer") { spike.scan() }
            case .scanning:
                if spike.found.isEmpty {
                    LabeledContent("Searching") { ProgressView() }
                }
                ForEach(spike.found) { found in
                    Button(found.name) { spike.connect(found) }
                }
            case .connecting:
                LabeledContent(spike.name) { ProgressView() }
            case .connected:
                LabeledContent(spike.name, value: "Connected")
                Button("Disconnect", role: .destructive) { spike.disconnect() }
            }
        } footer: {
            Text("Close Zwift, MyWhoosh and the Wahoo app first: the trainer may take one connection only.")
        }
    }

    private var readings: some View {
        Section("What the trainer says") {
            reading("FTMS", spike.ftms)
            reading("Zwift", spike.zwift)
            LabeledContent("Heart rate service", value: spike.heartRateService.map { "\($0) bpm" } ?? "Nothing")
        }
    }

    private func reading(_ title: String, _ reading: TrainerReading?) -> some View {
        LabeledContent(title) {
            if let reading {
                Text("\(reading.power.map(String.init) ?? "–") W, \(reading.cadence.map { String(Int($0)) } ?? "–") rpm, \(reading.heartRate.map(String.init) ?? "–") bpm")
            } else {
                Text("Nothing")
            }
        }
    }

    private var values: some View {
        Section("What to send") {
            value("Power", "\(spike.watts) W") { spike.watts = max(0, spike.watts + 10 * $0) }
            value("Gear ratio", String(format: "%.2f", spike.ratio)) { spike.ratio = max(0.5, spike.ratio + 0.2 * Double($0)) }
            value("Grade", String(format: "%.1f %%", spike.grade)) { spike.grade += 0.5 * Double($0) }
        }
    }

    private func value(_ title: String, _ shown: String, step: @escaping (Int) -> Void) -> some View {
        LabeledContent(title) {
            HStack {
                Button("−") { step(-1) }
                Text(shown).monospacedDigit().frame(minWidth: 70)
                Button("+") { step(1) }
            }
            .buttonStyle(.bordered)
        }
    }

    private var ftms: some View {
        Section {
            Button("Take control") { spike.sendFtms(Ftms.requestControl, "take control") }
            Button("Start") { spike.sendFtms(Ftms.start, "start") }
            Button("Hold the power") { spike.sendFtms(Ftms.targetPower(spike.watts), "target \(spike.watts) W") }
            Button("Set the grade") { spike.sendFtms(Ftms.simulation(grade: spike.grade), "grade \(spike.grade) %") }
        } header: {
            Text("FTMS")
        } footer: {
            Text("Take control first. Try this before greeting the trainer below, and again after: the greeting may switch FTMS off until the trainer is reconnected.")
        }
    }

    private var zwift: some View {
        Section {
            Button("Greet") { spike.sendZwift(ZwiftTrainer.greeting, "RideOn") }
            Button("Greet, with 02 01") { spike.sendZwift(ZwiftTrainer.greeting + [0x02, 0x01], "RideOn 02 01") }
            Button("Send 41 08 05") { spike.sendZwift([0x41, 0x08, 0x05], "what one project sends after the greeting") }
            Button("Set the gear ratio") { spike.sendZwift(ZwiftTrainer.gearRatio(spike.ratio), "gear ratio \(spike.ratio)") }
            Button("Ask for the gear ratio") { spike.sendZwift(ZwiftTrainer.askGearRatio, "ask for the gear ratio") }
            Button("Hold the power") { spike.sendZwift(ZwiftTrainer.targetPower(spike.watts), "target \(spike.watts) W") }
            Button("Set the grade") { spike.sendZwift(ZwiftTrainer.grade(spike.grade), "grade \(spike.grade) %") }
        } header: {
            Text("Zwift protocol")
        } footer: {
            Text("Greet first. Then change the gear ratio while pedalling steadily: the resistance should change like a shift.")
        }
    }

    private var log: some View {
        Section("Log") {
            #if !os(tvOS)
            ShareLink("Share the log", item: spike.logText)
            #endif
            ForEach(spike.log.suffix(60).reversed()) { line in
                Text(line.text).font(.caption.monospaced())
            }
        }
    }
}
