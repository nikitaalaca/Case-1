import Foundation
import Combine
import CoreBluetooth

struct DTCCode: Identifiable, Equatable {
    let id = UUID()
    let code: String
    let description: String
}

struct TelemetrySample: Identifiable {
    let id = UUID()
    let time: Date
    let coolant: Double
    let rpm: Double
    let speed: Double
    let voltage: Double
}

struct MaintenanceItem: Identifiable, Codable {
    var id = UUID()
    var title: String
    var intervalKm: Int
    var lastDoneKm: Int
}

struct TripRecord: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var distanceKm: Double
    var maxSpeed: Double
    var avgConsumption: Double
}

enum DriveProfile: String, CaseIterable, Identifiable {
    case warmup = "Прогрев"
    case highway = "Трасса"
    case sport = "Спорт"
    case diagnostic = "Диагностика"

    var id: String { rawValue }
    var pollInterval: TimeInterval {
        switch self {
        case .warmup: return 0.70
        case .highway: return 0.45
        case .sport: return 0.28
        case .diagnostic: return 0.22
        }
    }
}

final class BluetoothOBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var isConnected = false
    @Published private(set) var isScanning = false
    @Published var isDemoMode = false
    @Published var autoReconnect = true
    @Published var activeProfile: DriveProfile = .sport
    @Published var statusText = "Готов к поиску BLE-адаптера"

    // 15 датчиков OBD-II
    @Published var coolant: Double?
    @Published var rpm: Double?
    @Published var speedKmh: Double?
    @Published var throttlePct: Double?
    @Published var voltage: Double?
    @Published var adapterVoltage: Double?
    @Published var engineLoadPct: Double?
    @Published var intakeTempC: Double?
    @Published var mapKpa: Double?
    @Published var timingAdvanceDeg: Double?
    @Published var mafGs: Double?
    @Published var stftPct: Double?
    @Published var ltftPct: Double?
    @Published var fuelLevelPct: Double?
    @Published var runTimeSec: Int?

    // Тест генератора и АКБ
    @Published var batteryTestRunning = false
    @Published var batteryTestResult = "Нажмите «Запустить тест»"
    @Published var batteryTestMinV: Double = 0.0
    @Published var batteryTestMaxV: Double = 0.0
    private var batteryTestTimer: Timer?
    private var batteryTestTicks = 0

    // Статистика и автообслуживание (с сохранением в UserDefaults)
    @Published var tripDistanceKm: Double = 0.0
    @Published var tripMaxSpeed: Double = 0.0
    @Published var tripMaxRpm: Double = 0.0
    @Published var tripMaxCoolant: Double = 0.0
    @Published var tripMinVoltage: Double = 99.0
    @Published var odometerKm: Int = 148250 { didSet { persistState() } }
    @Published var savedTrips: [TripRecord] = [] { didSet { persistState() } }
    @Published var maintenanceItems: [MaintenanceItem] = [
        MaintenanceItem(title: "Замена масла 5W-40", intervalKm: 8000, lastDoneKm: 143500),
        MaintenanceItem(title: "Ремень ГРМ + ролик", intervalKm: 60000, lastDoneKm: 118000),
        MaintenanceItem(title: "Свечи зажигания", intervalKm: 30000, lastDoneKm: 132000),
        MaintenanceItem(title: "Воздушный фильтр", intervalKm: 15000, lastDoneKm: 141000),
        MaintenanceItem(title: "Антифриз (ОЖ)", intervalKm: 40000, lastDoneKm: 129000)
    ] { didSet { persistState() } }

    // Разгон 0–100 км/ч
    @Published var zeroToHundredRunning = false
    @Published var zeroToHundredResult: Double?
    private var zeroToHundredStart: Date?

    @Published var dtcCodes: [DTCCode] = []
    @Published var consoleLog: [String] = []
    @Published var history: [TelemetrySample] = []

    // Пороги тревог (с сохранением)
    @Published var overheatThreshold: Double = 98.0 { didSet { persistState() } }
    @Published var lowVoltageThreshold: Double = 12.8 { didSet { persistState() } }
    @Published var highVoltageThreshold: Double = 14.6 { didSet { persistState() } }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var responseBuffer = ""

    private var pollTimer: Timer?
    private var demoTimer: Timer?
    private var scanTimeoutWorkItem: DispatchWorkItem?
    private var pollIndex = 0
    private var didInitialize = false
    private var demoPhase: Double = 0
    private var demoRunTime: Int = 142
    private var lastSampleTime = Date()

    private let serviceUUIDs = [CBUUID(string: "FFE0"), CBUUID(string: "FFF0")]

    let vazDTCDictionary: [String: String] = [
        "P0102": "ДМРВ — низкий уровень сигнала",
        "P0103": "ДМРВ — высокий уровень сигнала",
        "P0112": "ДТВ — низкий сигнал",
        "P0115": "ДТОЖ — неисправность цепи",
        "P0117": "ДТОЖ — низкий уровень сигнала (проверь разъём)",
        "P0118": "ДТОЖ — высокий уровень сигнала (обрыв массы)",
        "P0122": "ДПДЗ — низкий уровень сигнала",
        "P0130": "Датчик кислорода (лямбда) — неисправность цепи",
        "P0171": "Слишком бедная смесь",
        "P0172": "Слишком богатая смесь",
        "P0300": "Множественные пропуски зажигания",
        "P0301": "Пропуски зажигания в 1-м цилиндре",
        "P0302": "Пропуски зажигания во 2-м цилиндре",
        "P0303": "Пропуски зажигания в 3-м цилиндре",
        "P0304": "Пропуски зажигания в 4-м цилиндре",
        "P0327": "Датчик детонации — низкий сигнал",
        "P0335": "ДПКВ — нет сигнала",
        "P0500": "Датчик скорости — нет сигнала",
        "P0505": "РХХ — нестабильный холостой ход",
        "P0562": "Бортсеть — пониженное напряжение",
        "P0563": "Бортсеть — повышенное напряжение"
    ]

    override init() {
        super.init()
        loadState()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    deinit {
        stopPolling()
        stopDemo()
        batteryTestTimer?.invalidate()
        scanTimeoutWorkItem?.cancel()
    }

    // MARK: - Persistence

    private func persistState() {
        let defaults = UserDefaults.standard
        defaults.set(odometerKm, forKey: "vazdrive.odometerKm")
        defaults.set(overheatThreshold, forKey: "vazdrive.overheatThreshold")
        defaults.set(lowVoltageThreshold, forKey: "vazdrive.lowVoltageThreshold")
        defaults.set(highVoltageThreshold, forKey: "vazdrive.highVoltageThreshold")
        if let encodedTO = try? JSONEncoder().encode(maintenanceItems) {
            defaults.set(encodedTO, forKey: "vazdrive.maintenanceItems")
        }
        if let encodedTrips = try? JSONEncoder().encode(savedTrips.prefix(30).map { $0 }) {
            defaults.set(encodedTrips, forKey: "vazdrive.savedTrips")
        }
    }

    private func loadState() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "vazdrive.odometerKm") != nil {
            odometerKm = defaults.integer(forKey: "vazdrive.odometerKm")
        }
        if defaults.object(forKey: "vazdrive.overheatThreshold") != nil {
            overheatThreshold = defaults.double(forKey: "vazdrive.overheatThreshold")
        }
        if let data = defaults.data(forKey: "vazdrive.maintenanceItems"),
           let items = try? JSONDecoder().decode([MaintenanceItem].self, from: data), !items.isEmpty {
            maintenanceItems = items
        }
        if let data = defaults.data(forKey: "vazdrive.savedTrips"),
           let trips = try? JSONDecoder().decode([TripRecord].self, from: data) {
            savedTrips = trips
        }
    }

    // MARK: - Computed diagnostics

    var isOverheating: Bool {
        guard let coolant else { return false }
        return coolant >= overheatThreshold
    }

    var isVoltageAlert: Bool {
        guard let v = voltage ?? adapterVoltage else { return false }
        return v < lowVoltageThreshold || v > highVoltageThreshold
    }

    var fuelTrimSummary: String {
        guard let s = stftPct, let l = ltftPct else { return "Нет данных" }
        let total = s + l
        if total > 8 { return "Бедная смесь (+\(String(format: "%.1f", total))%) — проверь подсос" }
        if total < -8 { return "Богатая смесь (\(String(format: "%.1f", total))%) — проверь форсунки/ДМРВ" }
        return "Норма (\(String(format: "%+.1f", total))%)"
    }

    var estimatedGear: String {
        guard let rpm, let speed = speedKmh, speed > 3 else { return "N" }
        let ratio = rpm / speed
        switch ratio {
        case 95...: return "1"
        case 62..<95: return "2"
        case 44..<62: return "3"
        case 32..<44: return "4"
        default: return "5"
        }
    }

    var instantFuelLph: Double? {
        guard let maf = mafGs else { return nil }
        return (maf * 3600.0) / (14.7 * 750.0)
    }

    var instantFuelL100km: Double? {
        guard let lph = instantFuelLph, let speed = speedKmh, speed > 5 else { return nil }
        return min((lph / speed) * 100.0, 35.0)
    }

    var estimatedRangeKm: Int? {
        guard let fuelPct = fuelLevelPct else { return nil }
        return Int((43.0 * (fuelPct / 100.0) / 8.0) * 100.0)
    }

    // MARK: - Battery & Generator test

    func startBatteryTest() {
        batteryTestTimer?.invalidate()
        batteryTestRunning = true
        batteryTestTicks = 0
        batteryTestMinV = 99.0
        batteryTestMaxV = 0.0
        batteryTestResult = "Замер 6 сек… включите фары и печку"

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            self.batteryTestTicks += 1
            if let v = self.voltage ?? self.adapterVoltage {
                self.batteryTestMinV = min(self.batteryTestMinV, v)
                self.batteryTestMaxV = max(self.batteryTestMaxV, v)
            }
            if self.batteryTestTicks >= 12 {
                t.invalidate()
                self.batteryTestRunning = false
                if self.batteryTestMaxV == 0 {
                    self.batteryTestResult = "Нет данных напряжения (подключите ELM или DEMO)"
                } else if self.batteryTestMinV < 12.6 {
                    self.batteryTestResult = String(format: "Просадка! Мин %.2fV / Макс %.2fV", self.batteryTestMinV, self.batteryTestMaxV)
                } else if self.batteryTestMaxV > 14.7 {
                    self.batteryTestResult = String(format: "Перезаряд! Мин %.2fV / Макс %.2fV", self.batteryTestMinV, self.batteryTestMaxV)
                } else {
                    self.batteryTestResult = String(format: "Норма: %.2fV – %.2fV", self.batteryTestMinV, self.batteryTestMaxV)
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        batteryTestTimer = timer
    }

    func exportCSV() -> String {
        var rows = ["time,coolant_C,rpm,speed_kmh,voltage_V"]
        let f = ISO8601DateFormatter()
        for s in history {
            rows.append("\(f.string(from: s.time)),\(String(format: "%.1f", s.coolant)),\(Int(s.rpm)),\(Int(s.speed)),\(String(format: "%.2f", s.voltage))")
        }
        return rows.joined(separator: "\n")
    }

    func resetTripStats() {
        if tripDistanceKm > 0.05 {
            savedTrips.insert(
                TripRecord(date: Date(), distanceKm: tripDistanceKm, maxSpeed: tripMaxSpeed, avgConsumption: instantFuelL100km ?? 7.8),
                at: 0
            )
            odometerKm += Int(tripDistanceKm)
        }
        tripDistanceKm = 0; tripMaxSpeed = 0; tripMaxRpm = 0; tripMaxCoolant = 0; tripMinVoltage = 99
        appendLog("Trip stats reset")
    }

    func toggleZeroToHundred() {
        if zeroToHundredRunning {
            zeroToHundredRunning = false; zeroToHundredStart = nil
        } else {
            zeroToHundredResult = nil; zeroToHundredRunning = true; zeroToHundredStart = Date()
            appendLog("0-100 timer armed")
        }
    }

    func markMaintenanceDone(_ item: MaintenanceItem) {
        if let idx = maintenanceItems.firstIndex(where: { $0.id == item.id }) {
            maintenanceItems[idx].lastDoneKm = odometerKm
        }
    }

    func setProfile(_ profile: DriveProfile) {
        activeProfile = profile
        if isConnected { startPolling() }
        appendLog("PROFILE → \(profile.rawValue) (\(profile.pollInterval)s)")
    }

    private func appendLog(_ line: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        consoleLog.append("[\(f.string(from: Date()))] \(line)")
        if consoleLog.count > 80 { consoleLog.removeFirst(consoleLog.count - 80) }
    }

    private func updateStatsAndRecord() {
        let now = Date()
        let dt = now.timeIntervalSince(lastSampleTime)
        lastSampleTime = now
        if let s = speedKmh {
            if dt > 0 && dt < 5 { tripDistanceKm += s * (dt / 3600.0) }
            if s > tripMaxSpeed { tripMaxSpeed = s }
            if zeroToHundredRunning, let start = zeroToHundredStart, s >= 100.0 {
                zeroToHundredResult = now.timeIntervalSince(start)
                zeroToHundredRunning = false
            }
        }
        if let r = rpm, r > tripMaxRpm { tripMaxRpm = r }
        if let c = coolant, c > tripMaxCoolant { tripMaxCoolant = c }
        if let v = voltage ?? adapterVoltage, v > 0 && v < tripMinVoltage { tripMinVoltage = v }

        guard let c = coolant, let r = rpm else { return }
        history.append(TelemetrySample(time: now, coolant: c, rpm: r, speed: speedKmh ?? 0, voltage: voltage ?? adapterVoltage ?? 0))
        if history.count > 60 { history.removeFirst(history.count - 60) }
    }

    // MARK: - Demo Mode

    func toggleDemoMode() {
        if isDemoMode {
            stopDemo()
            statusText = isConnected ? "Диагностика активна" : "Готов к поиску BLE-адаптера"
        } else {
            disconnect(keepDemoFlag: true)
            startDemo()
        }
    }

    func startDemo() {
        stopPolling()
        isDemoMode = true; isScanning = false; lastSampleTime = Date()
        statusText = "DEMO · ВАЗ 2114 (M73)"
        dtcCodes = [
            DTCCode(code: "P0115", description: vazDTCDictionary["P0115"] ?? "Ошибка ДТОЖ"),
            DTCCode(code: "P0505", description: vazDTCDictionary["P0505"] ?? "Ошибка РХХ")
        ]
        demoTimer?.invalidate()
        let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            guard let self, self.isDemoMode else { return }
            self.demoPhase += 0.14; self.demoRunTime += 1
            let wave = sin(self.demoPhase)
            let pulse = (sin(self.demoPhase * 0.42) + 1) * 0.5
            self.coolant = 90.0 + wave * 3.5
            self.rpm = 860.0 + pulse * 3000.0 + sin(self.demoPhase * 2.8) * 35.0
            self.speedKmh = max(0, pulse * 108.0)
            self.throttlePct = 10.0 + pulse * 62.0
            self.engineLoadPct = 22.0 + pulse * 56.0
            self.intakeTempC = 23.0 + wave * 2.0
            self.mapKpa = 36.0 + pulse * 56.0
            self.timingAdvanceDeg = 12.0 + pulse * 17.0
            self.mafGs = 2.8 + pulse * 17.5
            self.stftPct = wave * 2.8
            self.ltftPct = 1.4 + wave * 0.4
            self.fuelLevelPct = 64.0
            self.runTimeSec = self.demoRunTime
            self.voltage = 13.85 + wave * 0.25
            self.adapterVoltage = 13.92 + wave * 0.22
            self.updateStatsAndRecord()
        }
        RunLoop.main.add(timer, forMode: .common)
        demoTimer = timer
    }

    func stopDemo() {
        demoTimer?.invalidate(); demoTimer = nil; isDemoMode = false
        if !isConnected {
            coolant = nil; rpm = nil; speedKmh = nil; throttlePct = nil
            engineLoadPct = nil; intakeTempC = nil; mapKpa = nil
            timingAdvanceDeg = nil; mafGs = nil; stftPct = nil; ltftPct = nil
            fuelLevelPct = nil; runTimeSec = nil; voltage = nil; adapterVoltage = nil
            dtcCodes = []; history = []
        }
    }

    // MARK: - BLE

    func startScan() {
        stopDemo()
        guard central.state == .poweredOn else {
            statusText = central.state == .unknown ? "Запуск Bluetooth…" : "Включите Bluetooth"; return
        }
        guard !isScanning else { return }
        scanTimeoutWorkItem?.cancel()
        isScanning = true; statusText = "Поиск BLE ELM327…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.isScanning else { return }
            self.central.stopScan(); self.isScanning = false
            if !self.isConnected { self.statusText = "Адаптер не найден. Включите DEMO или проверьте BLE." }
        }
        scanTimeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
    }

    func disconnect(keepDemoFlag: Bool = false) {
        stopPolling(); scanTimeoutWorkItem?.cancel(); isScanning = false
        if !keepDemoFlag { stopDemo() }
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        isConnected = false; tx = nil; rx = nil; didInitialize = false
        if !isDemoMode { statusText = "Отключено" }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if !isConnected && !isDemoMode { statusText = "Bluetooth готов" }
        } else {
            stopPolling(); isConnected = false
            if !isDemoMode { statusText = "Bluetooth недоступен" }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? ""
        let name = (peripheral.name ?? advName).trimmingCharacters(in: .whitespacesAndNewlines)
        let matchesName = ["OBD", "ELM", "V-LINK", "IOS-VLINK", "VEEPEAK", "CARISTA", "KONNWEI"]
            .contains { name.localizedCaseInsensitiveContains($0) }
        let advServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let matchesService = !Set(advServices).isDisjoint(with: Set(serviceUUIDs))
        guard matchesName || matchesService else { return }
        guard self.peripheral == nil || self.peripheral?.identifier == peripheral.identifier else { return }
        scanTimeoutWorkItem?.cancel()
        self.peripheral = peripheral; peripheral.delegate = self
        central.stopScan(); isScanning = false
        statusText = "Подключение к \(name.isEmpty ? "ELM327" : name)…"
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        stopDemo(); isConnected = true; didInitialize = false; responseBuffer = ""; lastSampleTime = Date()
        statusText = "Подключён · поиск сервисов"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false; statusText = "Ошибка подключения: \(error?.localizedDescription ?? "BLE")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        stopPolling(); isConnected = false; tx = nil; rx = nil; didInitialize = false
        if autoReconnect && !isDemoMode {
            statusText = "Переподключение…"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in self?.startScan() }
        } else {
            statusText = isDemoMode ? "DEMO · ВАЗ 2114 (M73)" : "Соединение потеряно"
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else { statusText = "Ошибка сервисов BLE"; return }
        for service in services { peripheral.discoverCharacteristics(nil, for: service) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristics = service.characteristics else { return }
        for ch in characteristics {
            if ch.properties.contains(.write) || ch.properties.contains(.writeWithoutResponse) { tx = ch }
            if ch.properties.contains(.notify) || ch.properties.contains(.indicate) { rx = ch; peripheral.setNotifyValue(true, for: ch) }
        }
        if tx != nil && rx != nil && !didInitialize {
            didInitialize = true; statusText = "Инициализация ELM327…"
            send("ATZ\r")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, self.isConnected else { return }
                self.send("ATE0\r")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self.send("ATL0\r")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        self.send("ATSP0\r")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { self.startPolling() }
                    }
                }
            }
        }
    }

    func readDTCs() {
        if isDemoMode { statusText = "DEMO · Найдено ошибок: \(dtcCodes.count)"; return }
        guard isConnected else { return }
        send("03\r")
    }

    func clearDTCs() {
        if isDemoMode { dtcCodes = []; statusText = "DEMO · Ошибки сброшены"; return }
        guard isConnected else { return }
        send("04\r"); dtcCodes = []
    }

    func sendCustomCommand(_ cmd: String) {
        guard isConnected else { appendLog("CUSTOM (offline): \(cmd)"); return }
        send("\(cmd.trimmingCharacters(in: .whitespacesAndNewlines))\r")
    }

    private func send(_ command: String) {
        guard let peripheral, let tx else { return }
        appendLog("TX: \(command.trimmingCharacters(in: .whitespacesAndNewlines))")
        let type: CBCharacteristicWriteType = tx.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(Data(command.utf8), for: tx, type: type)
    }

    private func startPolling() {
        guard isConnected else { return }
        statusText = "Диагностика активна"
        pollTimer?.invalidate()
        let commands = ["010C\r", "010D\r", "0105\r", "0111\r", "0104\r", "0142\r", "ATRV\r", "010F\r", "010B\r", "010E\r", "0110\r", "0106\r", "0107\r", "012F\r", "011F\r"]
        let timer = Timer(timeInterval: activeProfile.pollInterval, repeats: true) { [weak self] _ in
            guard let self, self.isConnected else { return }
            self.send(commands[self.pollIndex])
            self.pollIndex = (self.pollIndex + 1) % commands.count
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
        send("010C\r")
    }

    private func stopPolling() { pollTimer?.invalidate(); pollTimer = nil }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, let chunk = String(data: data, encoding: .utf8) else { return }
        responseBuffer += chunk
        guard responseBuffer.contains(">") else { return }
        let response = responseBuffer; responseBuffer = ""
        appendLog("RX: \(response.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\r", with: " "))")
        parseOBDResponse(response)
    }

    private func parseOBDResponse(_ response: String) {
        let upper = response.uppercased()
        if upper.contains("NO DATA") || upper.contains("ERROR") || upper.contains("UNABLE") { return }
        if let range = upper.range(of: #"([0-9]+(?:\.[0-9]+)?)\s*V"#, options: .regularExpression),
           let value = Double(upper[range].replacingOccurrences(of: "V", with: "").trimmingCharacters(in: .whitespaces)) {
            adapterVoltage = value
        }
        let hexOnly = upper.filter(\.isHexDigit)
        guard hexOnly.count >= 4 else { return }
        var updated = false
        if let t = payload(after: "4104", in: hexOnly), let a = byte(t, at: 0) { engineLoadPct = Double(a) * 100.0 / 255.0 }
        if let t = payload(after: "4105", in: hexOnly), let a = byte(t, at: 0) { coolant = Double(a) - 40.0; updated = true }
        if let t = payload(after: "4106", in: hexOnly), let a = byte(t, at: 0) { stftPct = (Double(a) - 128.0) * 100.0 / 128.0 }
        if let t = payload(after: "4107", in: hexOnly), let a = byte(t, at: 0) { ltftPct = (Double(a) - 128.0) * 100.0 / 128.0 }
        if let t = payload(after: "410B", in: hexOnly), let a = byte(t, at: 0) { mapKpa = Double(a) }
        if let t = payload(after: "410C", in: hexOnly), let a = byte(t, at: 0), let b = byte(t, at: 2) { rpm = Double(a * 256 + b) / 4.0; updated = true }
        if let t = payload(after: "410D", in: hexOnly), let a = byte(t, at: 0) { speedKmh = Double(a); updated = true }
        if let t = payload(after: "410E", in: hexOnly), let a = byte(t, at: 0) { timingAdvanceDeg = Double(a) / 2.0 - 64.0 }
        if let t = payload(after: "410F", in: hexOnly), let a = byte(t, at: 0) { intakeTempC = Double(a) - 40.0 }
        if let t = payload(after: "4110", in: hexOnly), let a = byte(t, at: 0), let b = byte(t, at: 2) { mafGs = Double(a * 256 + b) / 100.0 }
        if let t = payload(after: "4111", in: hexOnly), let a = byte(t, at: 0) { throttlePct = Double(a) * 100.0 / 255.0 }
        if let t = payload(after: "411F", in: hexOnly), let a = byte(t, at: 0), let b = byte(t, at: 2) { runTimeSec = a * 256 + b }
        if let t = payload(after: "412F", in: hexOnly), let a = byte(t, at: 0) { fuelLevelPct = Double(a) * 100.0 / 255.0 }
        if let t = payload(after: "4142", in: hexOnly), let a = byte(t, at: 0), let b = byte(t, at: 2) { voltage = Double(a * 256 + b) / 1000.0; updated = true }
        if let p = payload(after: "43", in: hexOnly) { parseDTCBytes(p) }
        if updated { updateStatsAndRecord() }
    }

    private func payload(after pid: String, in hex: String) -> String? {
        guard let range = hex.range(of: pid) else { return nil }
        return String(hex[range.upperBound...])
    }

    private func parseDTCBytes(_ hex: String) {
        var found: [DTCCode] = []; var idx = 0
        while idx + 3 < hex.count {
            guard let b1 = byte(hex, at: idx), let b2 = byte(hex, at: idx + 2) else { break }
            idx += 4
            if b1 == 0 && b2 == 0 { continue }
            let prefix = ["P", "C", "B", "U"][(b1 >> 6) & 0x03]
            let code = String(format: "%@%X%X%X%X", prefix, (b1 >> 4) & 0x03, b1 & 0x0F, (b2 >> 4) & 0x0F, b2 & 0x0F)
            found.append(DTCCode(code: code, description: vazDTCDictionary[code] ?? "Код неисправности OBD-II"))
        }
        dtcCodes = found
    }

    private func byte(_ value: String, at offset: Int) -> Int? {
        let chars = Array(value)
        guard offset >= 0, offset + 1 < chars.count else { return nil }
        return Int(String(chars[offset...offset + 1]), radix: 16)
    }
}
