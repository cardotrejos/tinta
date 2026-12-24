import Foundation
import Observation
@preconcurrency import CoreBluetooth

/// The manager is created only on a foreground request. Pairing and PIN entry
/// belong to the OS. A new session owns one manager so cancelled callbacks
/// cannot complete the next print.
@Observable @MainActor
public final class NearbyPrinter: NSObject {
    public enum Phase: Equatable, Sendable {
        case idle, scanning, connecting, pairing, writing, painting, finished
        case failed(String)
    }
    public struct Candidate: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let title: String
    }
    public private(set) var phase: Phase = .idle
    public private(set) var fraction: Double = 0
    public private(set) var choices: [Candidate] = []
    public private(set) var receipt: PageReceipt?

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var found: [UUID:CBPeripheral] = [:]
    @ObservationIgnored private var peer: CBPeripheral?
    @ObservationIgnored private var channel: CBCharacteristic?
    @ObservationIgnored private var job: Update?
    @ObservationIgnored private var transfer: RadioTransfer?
    @ObservationIgnored private var timeout: Task<Void,Never>?
    @ObservationIgnored private var poll: Task<Void,Never>?

    public override init() { super.init() }

    public func search(_ update: Update) {
        cancel()
        job = update
        phase = .scanning
        deadline(60)
        central = CBCentralManager(delegate: self, queue: .main, options: [
            CBCentralManagerOptionShowPowerAlertKey:false
        ])
    }

    public func choose(_ candidate: Candidate) {
        guard phase == .scanning, let central, let peripheral = found[candidate.id] else { return }
        central.stopScan()
        phase = .connecting
        peer = peripheral
        peripheral.delegate = self
        deadline(25)
        central.connect(peripheral)
    }

    public func cancel() {
        finish(.idle)
        receipt = nil
        fraction = 0
    }

    private func finish(_ result: Phase) {
        timeout?.cancel()
        poll?.cancel()
        timeout = nil
        poll = nil
        if let central {
            central.delegate = nil
            if central.isScanning { central.stopScan() }
            peer?.delegate = nil
            if let peer, peer.state != .disconnected { central.cancelPeripheralConnection(peer) }
        }
        central = nil
        peer = nil
        channel = nil
        found.removeAll()
        choices.removeAll()
        transfer = nil
        job = nil
        phase = result
    }

    private func deadline(_ seconds: Int) {
        timeout?.cancel()
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            self?.finish(.failed("Tiempo agotado. Reabre Bluetooth en la pantalla y vuelve a buscar."))
        }
    }

    private func advance(_ event: (inout RadioTransfer) throws -> RadioTransfer.Step) {
        guard let peer, let channel, var link = transfer else { return }
        do {
            let step = try event(&link)
            transfer = link
            fraction = link.fraction
            switch step {
            case let .write(data):
                if phase != .pairing && phase != .writing {
                    phase = .pairing
                    deadline(90)
                } else {
                    if phase == .pairing { deadline(125) }
                    phase = .writing
                }
                peer.writeValue(data, for: channel, type: .withResponse)
            case .readAfterPaint:
                if phase != .painting { deadline(50) }
                phase = .painting
                poll?.cancel()
                poll = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
                    guard let self, self.phase == .painting, let c = self.channel else { return }
                    self.peer?.readValue(for: c)
                }
            case .complete:
                let update = link.update
                // GATT confirms the update CRC. It does not return a full USB status or RTC.
                receipt = PageReceipt(model: update.profile.model, crc: update.checksum,
                                      bytes: update.payload.count, clockValid: false, status: nil)
                finish(.finished)
            }
        } catch { finish(.failed(error.localizedDescription)) }
    }
}

extension NearbyPrinter: @preconcurrency CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ manager: CBCentralManager) {
        guard manager === central, let job else { return }
        switch manager.state {
        case .unknown, .resetting: break
        case .unauthorized: finish(.failed("Permite el uso de Bluetooth en Privacidad y seguridad."))
        case .unsupported: finish(.failed("Este equipo no dispone de Bluetooth LE."))
        case .poweredOff: finish(.failed("Activa Bluetooth para conectar la pantalla."))
        case .poweredOn:
            if phase == .scanning {
                let service = CBUUID(string: RadioTransfer.service(for: job.profile))
                manager.scanForPeripherals(withServices: [service])
            }
        @unknown default: finish(.failed("Bluetooth no está disponible."))
        }
    }

    public func centralManager(_ manager: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String:Any], rssi: NSNumber) {
        guard manager === central, phase == .scanning, let job, found[peripheral.identifier] == nil else { return }
        found[peripheral.identifier] = peripheral
        let name = job.profile.model
        choices.append(Candidate(id: peripheral.identifier, title: "\(name) · \(choices.count + 1)"))
    }

    public func centralManager(_ manager: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard manager === central, peripheral === peer, let job else { return }
        peripheral.discoverServices([CBUUID(string: RadioTransfer.service(for: job.profile))])
    }

    public func centralManager(_ manager: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard manager === central, peripheral === peer else { return }
        finish(.failed("No se pudo establecer la conexión. Vuelve a buscar la pantalla."))
    }

    public func centralManager(_ manager: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                               error: Error?) {
        guard manager === central, peripheral === peer else { return }
        finish(.failed("Se perdió la conexión antes de confirmar la página."))
    }
}

extension NearbyPrinter: @preconcurrency CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === peer, let job else { return }
        let expected = CBUUID(string: RadioTransfer.service(for: job.profile))
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == expected }) else {
            finish(.failed("El dispositivo no ofrece el servicio de Tinta."))
            return
        }
        peripheral.discoverCharacteristics([CBUUID(string: RadioTransfer.characteristic)], for: service)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                           error: Error?) {
        guard peripheral === peer, let job else { return }
        guard error == nil,
              let c = service.characteristics?.first(where: { $0.uuid == CBUUID(string: RadioTransfer.characteristic) }),
              c.properties.contains([.read,.write]) else {
            finish(.failed("La pantalla no ofrece el canal de lectura y escritura."))
            return
        }
        do {
            // Acknowledged writes can report the larger prepared-write limit.
            // Bound each packet to one ATT payload even on a small negotiated MTU.
            let limit = min(peripheral.maximumWriteValueLength(for: .withoutResponse),
                            peripheral.maximumWriteValueLength(for: .withResponse))
            transfer = try RadioTransfer(job, mtuPayload: limit)
            channel = c
            peripheral.readValue(for: c)
        } catch { finish(.failed(error.localizedDescription)) }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        guard peer === peripheral, characteristic === channel else { return }
        guard error == nil, let value = characteristic.value else {
            finish(.failed("No llegó la confirmación de la pantalla."))
            return
        }
        advance { try $0.read(value) }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        guard peer === peripheral, characteristic === channel else { return }
        if let error {
            finish(.failed("No se confirmó la escritura. \(error.localizedDescription)"))
            return
        }
        advance { try $0.didWrite() }
    }
}
