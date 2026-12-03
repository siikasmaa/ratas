import CoreBluetooth
import Observation
import RatasKit

/// Joins the two ends: presses from the Di2 go out as buttons to the trainer app.
@MainActor
@Observable
final class Bridge {
    struct Bike: Identifiable {
        var id: UUID
        var name: String
    }

    private(set) var di2State = Di2Central.State.idle
    private(set) var bikes: [Bike] = []
    private(set) var bikeName: String?
    private(set) var battery: Int?
    private(set) var hasSavedBike = false

    private(set) var listening = false
    private(set) var appConnected = false
    private(set) var app: ControllerServer.App?
    private(set) var serverFailure: String?

    private(set) var lastPress: Press?
    private(set) var lastReport: [UInt8] = []

    var mapping: Mapping {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(mapping), forKey: Self.mappingKey) }
    }

    @ObservationIgnored private let di2 = Di2Central()
    @ObservationIgnored private let server = ControllerServer()
    @ObservationIgnored private var tracker = DflyTracker()

    private static let mappingKey = "mapping"

    init() {
        mapping = UserDefaults.standard.data(forKey: Self.mappingKey)
            .flatMap { try? JSONDecoder().decode(Mapping.self, from: $0) } ?? .shifting
        di2.onChange = { [weak self] in self?.refresh() }
        di2.onReport = { [weak self] in self?.report($0) }
        server.onChange = { [weak self] in self?.refresh() }
        refresh()
    }

    func start() { server.start() }
    func scan() { di2.scan() }
    func forgetBike() { di2.forget() }

    func connect(_ bike: Bike) {
        guard let peripheral = di2.found.first(where: { $0.identifier == bike.id }) else { return }
        di2.connect(peripheral)
    }

    func takes(_ button: ObcButton) -> Bool { server.takes(button) }

    func send(_ button: ObcButton) { server.tap(button) }

    private func report(_ bytes: [UInt8]) {
        lastReport = bytes
        for press in tracker.presses(in: bytes) {
            lastPress = press
            if let button = mapping.actions[press] { server.tap(button) }
        }
    }

    private func refresh() {
        if di2.state != .connected { tracker.reset() }
        di2State = di2.state
        bikes = di2.found.map { Bike(id: $0.identifier, name: $0.name ?? "Di2") }
        bikeName = di2.name
        battery = di2.battery
        hasSavedBike = di2.hasSavedBike
        listening = server.listening
        appConnected = server.connected
        app = server.app
        serverFailure = server.failure
    }
}
