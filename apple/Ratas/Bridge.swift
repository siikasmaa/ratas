import CoreBluetooth
import Observation
import RatasKit

/// Joins the two ends: presses from the Di2 and the Zwift Click go out as buttons to the trainer app.
@MainActor
@Observable
final class Bridge {
    enum Source: Hashable {
        case di2
        case click(ClickSide)

        static let all = [Source.di2, .click(.left), .click(.right)]
    }

    struct Accessory {
        struct Found: Identifiable {
            var id: UUID
            var name: String
        }

        var state = AccessoryCentral.State.idle
        var found: [Found] = []
        var name = ""
        var battery: Int?
        var isSaved = false
        /// A puck that Zwift has locked says so and stops reporting.
        var stopped = false
    }

    private(set) var accessories: [Source: Accessory] = [:]

    private(set) var listening = false
    private(set) var appConnected = false
    private(set) var app: ControllerServer.App?
    private(set) var serverFailure: String?

    private(set) var lastPress: Press?
    /// The press to light up on the screen for a moment.
    private(set) var flashing: Press?
    private(set) var heldClickButtons: Set<ClickButton> = []
    private(set) var lastReports: [Source: [UInt8]] = [:]

    var mapping: Mapping {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(mapping), forKey: Self.mappingKey) }
    }

    var clickMapping: [ClickButton: ObcButton] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(clickMapping), forKey: Self.clickMappingKey) }
    }

    @ObservationIgnored private let centrals: [Source: AccessoryCentral] = [
        .di2: AccessoryCentral(.di2),
        .click(.left): AccessoryCentral(.click(.left)),
        .click(.right): AccessoryCentral(.click(.right)),
    ]
    @ObservationIgnored private let server = ControllerServer()
    @ObservationIgnored private var tracker = DflyTracker()
    @ObservationIgnored private var clickTrackers = [ClickSide.left: ClickTracker(.left), .right: ClickTracker(.right)]
    /// The pucks' own battery reports. They are used when a puck has no battery service.
    @ObservationIgnored private var clickBattery: [ClickSide: Int] = [:]
    @ObservationIgnored private var stopped: Set<ClickSide> = []
    @ObservationIgnored private var flash: Task<Void, Never>?

    private static let mappingKey = "mapping"
    private static let clickMappingKey = "click.mapping"
    private static let clickDefaults: [ClickButton: ObcButton] = [
        .plus: .shiftUp, .minus: .shiftDown,
        .left: .steerLeft, .right: .steerRight, .up: .up, .down: .down,
        .a: .select, .b: .back,
    ]

    init() {
        mapping = UserDefaults.standard.data(forKey: Self.mappingKey)
            .flatMap { try? JSONDecoder().decode(Mapping.self, from: $0) } ?? .shifting
        clickMapping = UserDefaults.standard.data(forKey: Self.clickMappingKey)
            .flatMap { try? JSONDecoder().decode([ClickButton: ObcButton].self, from: $0) } ?? Self.clickDefaults
        for (source, central) in centrals {
            central.onChange = { [weak self] in self?.refresh() }
            central.onReport = { [weak self] in self?.report($0, from: source) }
        }
        server.onChange = { [weak self] in self?.refresh() }
        refresh()
    }

    func start() { server.start() }
    func scan(_ source: Source) { centrals[source]!.scan() }
    func forget(_ source: Source) { centrals[source]!.forget() }

    func connect(_ found: Accessory.Found, _ source: Source) {
        let central = centrals[source]!
        guard let peripheral = central.found.first(where: { $0.identifier == found.id }) else { return }
        central.connect(peripheral)
    }

    func takes(_ button: ObcButton) -> Bool { server.takes(button) }

    func send(_ button: ObcButton) { server.tap(button) }

    private func report(_ bytes: [UInt8], from source: Source) {
        switch source {
        case .di2:
            lastReports[source] = bytes
            for press in tracker.presses(in: bytes) {
                lastPress = press
                light(press)
                if let button = mapping.actions[press] { server.tap(button) }
            }
        case .click(let side):
            guard let report = decodeClick(bytes) else { return }
            switch report {
            case .buttons:
                lastReports[source] = bytes
                forward(clickTrackers[side]!.changes(in: report))
                if stopped.remove(side) != nil { refresh() }
            case .battery(let percent):
                clickBattery[side] = percent
                refresh()
            case .stopped:
                lastReports[source] = bytes
                stopped.insert(side)
                refresh()
            case .idle:
                break
            }
        }
    }

    private func light(_ press: Press) {
        flashing = press
        flash?.cancel()
        flash = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { flashing = nil }
        }
    }

    /// A puck says when a button goes down and when it comes up, so the trainer app sees it held.
    private func forward(_ changes: [ClickChange]) {
        for change in changes {
            if change.pressed { heldClickButtons.insert(change.button) } else { heldClickButtons.remove(change.button) }
            if let button = clickMapping[change.button] { server.set(button, pressed: change.pressed) }
        }
    }

    private func refresh() {
        if centrals[.di2]!.state != .connected { tracker.reset() }
        for side in ClickSide.allCases {
            if centrals[.click(side)]!.state != .connected {
                clickBattery[side] = nil
                stopped.remove(side)
            }
            if centrals[.click(side)]!.state != .connected || stopped.contains(side) {
                forward(clickTrackers[side]!.releaseAll())
            }
        }
        for (source, central) in centrals {
            var side: ClickSide?
            if case .click(let puck) = source { side = puck }
            let unnamed = side == nil ? "Di2" : "Zwift Click"
            accessories[source] = Accessory(
                state: central.state,
                found: central.found.map { .init(id: $0.identifier, name: $0.name ?? unnamed) },
                name: central.name ?? unnamed,
                battery: central.battery ?? side.flatMap { clickBattery[$0] },
                isSaved: central.isSaved,
                stopped: side.map(stopped.contains) ?? false
            )
        }
        listening = server.listening
        appConnected = server.connected
        app = server.app
        serverFailure = server.failure
    }
}
