import CoreBluetooth

/// The real thing: CoreBluetooth, on the main queue.
@MainActor
final class BluetoothRadio: NSObject, LightRadio {
    weak var delegate: (any LightRadioDelegate)?

    private static let service = CBUUID(string: "FFF0")
    private static let control = CBUUID(string: "FFF3")

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    /// Where each connected light takes its messages.
    private var controls: [UUID: CBCharacteristic] = [:]
    /// Lights to stay connected to.
    private var wanted: Set<UUID> = []
    private var isScanning = false

    func start() {
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
    }

    func startScanning() {
        isScanning = true
        guard let central, central.state == .poweredOn else { return }
        // Lights don't always announce their service, so look at every device and go by its name.
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        // A light that another app on this iPhone is using doesn't show up in a scan.
        for peripheral in central.retrieveConnectedPeripherals(withServices: [Self.service]) {
            found(peripheral, name: peripheral.name, signal: nil)
        }
    }

    private func found(_ peripheral: CBPeripheral, name: String?, signal: Int?) {
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return }
        if peripherals[peripheral.identifier] == nil { peripherals[peripheral.identifier] = peripheral }
        delegate?.radioDidFind(FoundLight(id: peripheral.identifier, name: name, signal: signal))
    }

    func stopScanning() {
        isScanning = false
        if let central, central.state == .poweredOn { central.stopScan() }
    }

    func connect(_ id: UUID) {
        wanted.insert(id)
        guard let central, central.state == .poweredOn, controls[id] == nil else { return }
        guard let peripheral = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        peripherals[id] = peripheral
        peripheral.delegate = self
        // This never times out: iOS connects as soon as the light is in reach.
        central.connect(peripheral)
    }

    func disconnect(_ id: UUID) {
        wanted.remove(id)
        controls[id] = nil
        if let central, central.state == .poweredOn, let peripheral = peripherals[id] {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    func write(_ message: Data, to id: UUID) {
        guard let peripheral = peripherals[id], let control = controls[id], peripheral.state == .connected else { return }
        let type: CBCharacteristicWriteType = control.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(message, for: control, type: type)
    }

    private func dropEverything() {
        for id in controls.keys { delegate?.radioDidDisconnect(id) }
        controls = [:]
        peripherals = [:]
    }
}

extension BluetoothRadio: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            delegate?.radioDidChange(to: .ready)
            for id in wanted { connect(id) }
            if isScanning { startScanning() }
        case .poweredOff:
            dropEverything()
            delegate?.radioDidChange(to: .off)
        case .unauthorized:
            delegate?.radioDidChange(to: .notAllowed)
        case .unsupported:
            delegate?.radioDidChange(to: .unsupported)
        default:
            dropEverything()
            delegate?.radioDidChange(to: .starting)
        }
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi: NSNumber
    ) {
        // 127 means iOS couldn't measure the signal this time. The next announcement follows soon.
        guard rssi.intValue != 127 else { return }
        found(peripheral, name: advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name, signal: rssi.intValue)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
        tryAgain(peripheral.identifier)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?) {
        let id = peripheral.identifier
        if controls.removeValue(forKey: id) != nil { delegate?.radioDidDisconnect(id) }
        tryAgain(id)
    }

    private func tryAgain(_ id: UUID) {
        guard wanted.contains(id) else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            if wanted.contains(id) { connect(id) }
        }
    }
}

extension BluetoothRadio: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            // No error means it answered, and simply isn't an ELK light.
            if error == nil { reject(peripheral.identifier) }
            return
        }
        peripheral.discoverCharacteristics([Self.control], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        guard let control = service.characteristics?.first(where: { $0.uuid == Self.control }) else {
            if error == nil { reject(peripheral.identifier) }
            return
        }
        guard wanted.contains(peripheral.identifier) else { return }
        controls[peripheral.identifier] = control
        delegate?.radioDidConnect(peripheral.identifier)
    }

    private func reject(_ id: UUID) {
        disconnect(id)
        delegate?.radioDidReject(id)
    }
}
