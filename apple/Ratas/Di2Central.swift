import CoreBluetooth
import RatasKit

/// Finds a Di2, stays connected to it and passes on its D-Fly reports.
@MainActor
final class Di2Central: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    enum State: Equatable {
        case bluetoothOff, unauthorized, idle, scanning, connecting, connected
    }

    private(set) var state = State.idle
    private(set) var found: [CBPeripheral] = []
    private(set) var name: String?
    private(set) var battery: Int?

    var onChange: () -> Void = {}
    var onReport: ([UInt8]) -> Void = { _ in }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?

    private static let savedKey = "di2.peripheral"
    private static let information = CBUUID(string: Shimano.informationService)
    private static let dfly = CBUUID(string: Shimano.dflyChannels)
    private static let batteryService = CBUUID(string: "180F")
    private static let batteryLevel = CBUUID(string: "2A19")
    /// Company identifier 0x044A, as it appears at the start of manufacturer data.
    private static let shimano: [UInt8] = [0x4A, 0x04]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var hasSavedBike: Bool { UserDefaults.standard.string(forKey: Self.savedKey) != nil }

    func scan() {
        guard central.state == .poweredOn else { return }
        found = []
        central.scanForPeripherals(withServices: nil)
        set(.scanning)
    }

    func connect(_ peripheral: CBPeripheral) {
        central.stopScan()
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.savedKey)
        open(peripheral)
    }

    func forget() {
        UserDefaults.standard.removeObject(forKey: Self.savedKey)
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        name = nil
        battery = nil
        set(.idle)
    }

    private func open(_ peripheral: CBPeripheral) {
        self.peripheral = peripheral
        peripheral.delegate = self
        name = peripheral.name
        // A connection request does not time out, so this also waits for a sleeping bike to wake.
        central.connect(peripheral)
        set(.connecting)
    }

    private func reconnect() {
        guard central.state == .poweredOn,
              let saved = UserDefaults.standard.string(forKey: Self.savedKey).flatMap(UUID.init),
              let known = central.retrievePeripherals(withIdentifiers: [saved]).first
        else { return }
        open(known)
    }

    private func set(_ next: State) {
        state = next
        onChange()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            set(.idle)
            reconnect()
        case .unauthorized:
            set(.unauthorized)
        default:
            set(.bluetoothOff)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        let maker = (advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data).map { Array($0.prefix(2)) }
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard maker == Self.shimano || services.contains(Self.information) else { return }
        guard !found.contains(where: { $0.identifier == peripheral.identifier }) else { return }
        found.append(peripheral)
        onChange()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        name = peripheral.name
        set(.connected)
        peripheral.discoverServices([Self.information, Self.batteryService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        reconnect()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard hasSavedBike else { return }
        reconnect()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(service.uuid == Self.information ? [Self.dfly] : [Self.batteryLevel], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            peripheral.setNotifyValue(true, for: characteristic)
            if characteristic.uuid == Self.batteryLevel { peripheral.readValue(for: characteristic) }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let value = characteristic.value else { return }
        if characteristic.uuid == Self.dfly {
            onReport(Array(value))
        } else if characteristic.uuid == Self.batteryLevel, let level = value.first {
            battery = Int(level)
            onChange()
        }
    }
}
