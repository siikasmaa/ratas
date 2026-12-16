import CoreBluetooth
import RatasKit

/// Finds a smart trainer, connects to it and switches on everything it can notify.
/// It does not know what the bytes mean: that is for whoever listens.
@MainActor
final class TrainerCentral: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    enum State: Equatable {
        case bluetoothOff, unauthorized, idle, scanning, connecting, connected
    }

    private(set) var state = State.idle
    private(set) var found: [CBPeripheral] = []
    private(set) var name: String?

    var onChange: () -> Void = {}
    var onValue: (CBUUID, [UInt8]) -> Void = { _, _ in }
    /// Things worth a line in a log: what the trainer has, and what went wrong.
    var onNote: (String) -> Void = { _ in }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var characteristics: [CBUUID: CBCharacteristic] = [:]

    private static let advertised = [Ftms.service, Zwift.service, "00000001-19CA-4651-86E5-FA29DCDD09D1"].map(CBUUID.init(string:))

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func scan() {
        guard central.state == .poweredOn else { return }
        found = []
        central.scanForPeripherals(withServices: nil)
        set(.scanning)
    }

    func connect(_ peripheral: CBPeripheral) {
        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        name = peripheral.name
        central.connect(peripheral)
        set(.connecting)
    }

    func disconnect() {
        central.stopScan()
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        dropped()
    }

    /// False when the trainer has no such characteristic.
    func write(_ bytes: [UInt8], to uuid: CBUUID) -> Bool {
        guard let peripheral, let characteristic = characteristics[uuid] else { return false }
        // The FTMS control point only takes a write it can answer. Zwift's takes either.
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(Data(bytes), for: characteristic, type: type)
        return true
    }

    private func dropped() {
        peripheral = nil
        characteristics = [:]
        set(central.state == .poweredOn ? .idle : .bluetoothOff)
    }

    private func set(_ next: State) {
        state = next
        onChange()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: set(.idle)
        case .unauthorized: set(.unauthorized)
        default: set(.bluetoothOff)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard services.contains(where: Self.advertised.contains) else { return }
        guard !found.contains(where: { $0.identifier == peripheral.identifier }) else { return }
        found.append(peripheral)
        onChange()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        name = peripheral.name
        set(.connected)
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        onNote("Could not connect: \(error?.localizedDescription ?? "no reason given")")
        dropped()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        onNote("Disconnected\(error.map { ": \($0.localizedDescription)" } ?? "")")
        dropped()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            characteristics[characteristic.uuid] = characteristic
            onNote("Has \(service.uuid.uuidString) / \(characteristic.uuid.uuidString) \(characteristic.properties.names)")
            if !characteristic.properties.isDisjoint(with: [.notify, .indicate]) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error { onNote("No reports from \(characteristic.uuid.uuidString): \(error.localizedDescription)") }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error { onNote("Write to \(characteristic.uuid.uuidString) refused: \(error.localizedDescription)") }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let value = characteristic.value else { return }
        onValue(characteristic.uuid, Array(value))
    }
}

private extension CBCharacteristicProperties {
    var names: String {
        let all: [(CBCharacteristicProperties, String)] = [
            (.read, "read"), (.write, "write"), (.writeWithoutResponse, "write without response"),
            (.notify, "notify"), (.indicate, "indicate"),
        ]
        return all.filter { contains($0.0) }.map(\.1).joined(separator: ", ")
    }
}
