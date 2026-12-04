import Foundation
import Network
import RatasKit
import UIKit

/// The OpenBikeControl controller a trainer app connects to: a Bonjour
/// service and the TCP connections made to it.
@MainActor
final class ControllerServer {
    struct App: Equatable {
        var id: String
        var version: String
        /// Empty when the app takes every button.
        var buttons: [UInt8]
    }

    private(set) var listening = false
    private(set) var connected = false
    private(set) var app: App?
    private(set) var failure: String?

    var onChange: () -> Void = {}

    private var listener: NWListener?
    private var connections: [ObjectIdentifier: (connection: NWConnection, rest: [UInt8])] = [:]
    private var status: Task<Void, Never>?

    private static let pressLength = Duration.milliseconds(80)

    /// Starts the listener unless it is already running. The system may take
    /// it away while the app is in the background, so this is called again on
    /// every return to the foreground.
    func start() {
        guard listener == nil else { return }
        do {
            let tcp = NWProtocolTCP.Options()
            tcp.noDelay = true
            let listener = try NWListener(using: NWParameters(tls: nil, tcp: tcp))
            let device = UIDevice.current
            listener.service = NWListener.Service(
                name: "Ratas",
                type: OpenBikeControl.serviceType,
                txtRecord: NWTXTRecord([
                    "version": "1",
                    "id": device.identifierForVendor?.uuidString ?? "ratas",
                    "name": "Ratas",
                    "service-uuids": OpenBikeControl.serviceUUID,
                    "manufacturer": "ratas",
                    "model": device.model,
                ])
            )
            listener.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.listenerChanged(state) }
            }
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            listener.start(queue: .main)
            self.listener = listener
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        status = status ?? Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                self?.send(encodeStatus(battery: nil, ready: true))
            }
        }
        onChange()
    }

    /// Presses a button and lets go of it.
    func tap(_ button: ObcButton) {
        set(button, pressed: true)
        Task {
            try? await Task.sleep(for: Self.pressLength)
            set(button, pressed: false)
        }
    }

    func set(_ button: ObcButton, pressed: Bool) {
        send(encodeButtons([(button, pressed ? 1 : 0)]))
    }

    func takes(_ button: ObcButton) -> Bool {
        guard let buttons = app?.buttons, !buttons.isEmpty else { return true }
        return buttons.contains(button.rawValue)
    }

    private func send(_ bytes: [UInt8]) {
        for (connection, _) in connections.values {
            connection.send(content: Data(bytes), completion: .idempotent)
        }
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            listening = true
        case .failed(let error), .waiting(let error):
            failure = error.localizedDescription
            fallthrough
        case .cancelled:
            listening = false
            listener?.cancel()
            listener = nil
        default:
            break
        }
        onChange()
    }

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        connections[id] = (connection, [])
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready:
                    self?.send(encodeStatus(battery: nil, ready: true))
                case .failed, .cancelled:
                    self?.drop(id)
                default:
                    break
                }
                self?.connectionsChanged()
            }
        }
        connection.start(queue: .main)
        receive(from: connection)
    }

    private func receive(from connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, finished, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                let id = ObjectIdentifier(connection)
                if let data, var entry = self.connections[id] {
                    let read = readAppMessages(entry.rest + data)
                    entry.rest = read.rest
                    self.connections[id] = entry
                    for case .appInfo(let appId, let appVersion, let buttons) in read.messages {
                        self.app = App(id: appId, version: appVersion, buttons: buttons)
                        self.onChange()
                    }
                }
                if finished || error != nil {
                    connection.cancel()
                    self.drop(id)
                    self.connectionsChanged()
                } else {
                    self.receive(from: connection)
                }
            }
        }
    }

    private func drop(_ id: ObjectIdentifier) {
        connections[id] = nil
    }

    private func connectionsChanged() {
        connected = connections.values.contains { $0.connection.state == .ready }
        if connections.isEmpty { app = nil }
        onChange()
    }
}
