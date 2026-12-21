import SwiftUI
import MapKit
import MediaPlayer
import Charts

struct DashboardView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @State private var selectedTab = 0
    @State private var showSafety = false
    @State private var showHUD = false
    @State private var showConsole = false
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183),
            span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12)
        )
    )
    @State private var isPlayingMedia = false
    @State private var nowPlayingTitle = "Системный плеер iPhone"
    @State private var nowPlayingArtist = "Нажмите Play для управления"

    private let accent = Color(red: 0.30, green: 0.72, blue: 1.0)
    private let glassTint = Color(red: 0.65, green: 0.88, blue: 1.0)

    var body: some View {
        ZStack {
            liquidGlassBackdrop
            VStack(spacing: 0) {
                topBar
                Group {
                    switch selectedTab {
                    case 0: home
                    case 1: maps
                    case 2: media
                    case 3: diagnostics
                    default: settings
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity.combined(with: .scale(scale: 0.985)))

                bottomBar
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { syncNowPlaying() }
        .fullScreenCover(isPresented: $showHUD) {
            hudOverlay
        }
        .sheet(isPresented: $showConsole) {
            consoleSheet
        }
        .alert("Безопасность", isPresented: $showSafety) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text("Используйте приложение только на стоянке. Не отвлекайтесь от дороги во время движения.")
        }
    }

    private var liquidGlassBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.10),
                    Color(red: 0.06, green: 0.11, blue: 0.20),
                    Color(red: 0.02, green: 0.03, blue: 0.07)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill((obd.isOverheating ? Color.red : accent).opacity(0.24))
                .frame(width: 340, height: 340)
                .blur(radius: 95)
                .offset(x: -120, y: -220)
            Circle()
                .fill(Color.purple.opacity(0.18))
                .frame(width: 300, height: 300)
                .blur(radius: 100)
                .offset(x: 150, y: 180)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: obd.isOverheating)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(glassTint.opacity(0.32), lineWidth: 1)
                    )
                    .frame(width: 42, height: 42)
                Image(systemName: "steeringwheel")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("VAZ DRIVE")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .tracking(1.1)
                Text("2114 · 1.6 8V · M73")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.48))
            }

            Spacer()

            Button {
                showHUD = true
            } label: {
                Image(systemName: "rectangle.and.text.magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(8)
                    .liquidGlass(cornerRadius: 999)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    obd.toggleDemoMode()
                }
            } label: {
                Text(obd.isDemoMode ? "DEMO ON" : "DEMO")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(obd.isDemoMode ? .cyan : .white.opacity(0.75))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        Capsule().fill(obd.isDemoMode ? Color.cyan.opacity(0.18) : Color.white.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Circle()
                    .fill(obd.isConnected ? Color.green : (obd.isDemoMode ? Color.cyan : Color.orange))
                    .frame(width: 7, height: 7)
                Text(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "OFF"))
                    .font(.system(size: 9, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .liquidGlass(cornerRadius: 999)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var home: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.52))
                        Text(Date.now.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 40, weight: .light, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(
                            LinearGradient(colors: [.white, accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .shadow(color: accent.opacity(0.35), radius: 22)
                }
                .padding(16)
                .liquidGlass(cornerRadius: 26)

                HStack(spacing: 10) {
                    shortcut("Карты", icon: "map.fill", color: .cyan) { selectedTab = 1 }
                    shortcut("Музыка", icon: "waveform", color: .purple) { selectedTab = 2 }
                    shortcut("Авто", icon: "waveform.path.ecg", color: .green) { selectedTab = 3 }
                    shortcut("HUD", icon: "speedometer", color: .orange) { showHUD = true }
                }

                // Сценарии езды
                HStack(spacing: 8) {
                    ForEach(DriveProfile.allCases) { profile in
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                obd.setProfile(profile)
                            }
                        } label: {
                            Text(profile.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    Capsule().fill(obd.activeProfile == profile ? accent.opacity(0.28) : Color.white.opacity(0.06))
                                )
                                .foregroundStyle(obd.activeProfile == profile ? .white : .white.opacity(0.62))
                        }
                        .buttonStyle(.plain)
                    }
                }

                vehicleCard

                HStack(spacing: 11) {
                    infoCard("Автомобиль", value: "ВАЗ 2114", detail: "1.6 · 8 клапанов", icon: "car.side.fill")
                    infoCard("Контроллер", value: "M73", detail: "Ителма · E3", icon: "cpu")
                }

                Button { showSafety = true } label: {
                    Label("Безопасность за рулём", systemImage: "hand.raised.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.46))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 18)
        }
    }

    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("СОСТОЯНИЕ АВТОМОБИЛЯ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.48))
                    if obd.isOverheating {
                        Text("Внимание: перегрев ОЖ!")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.red)
                    } else if obd.isVoltageAlert {
                        Text("Отклонение напряжения бортсети")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.orange)
                    } else {
                        Text(obd.isConnected ? "Данные в реальном времени" : (obd.isDemoMode ? "Симуляция датчиков активна" : "Ожидание подключения OBD"))
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                Spacer()
                Text(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "IDLE"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(obd.isConnected ? .green : (obd.isDemoMode ? .cyan : .orange))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background((obd.isConnected ? Color.green : (obd.isDemoMode ? Color.cyan : Color.orange)).opacity(0.15), in: Capsule())
            }

            HStack(spacing: 0) {
                metric("ОЖ", value: obd.coolant.map { "\(Int($0))°" } ?? "—", icon: "thermometer.medium", color: obd.isOverheating ? .red : .orange)
                metric("Обороты", value: obd.rpm.map { "\(Int($0))" } ?? "—", icon: "gauge.with.needle", color: accent)
                metric("Скорость", value: obd.speedKmh.map { "\(Int($0))" } ?? "—", icon: "speedometer", color: .mint)
                metric("Бортсеть", value: (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "—", icon: "bolt.fill", color: obd.isVoltageAlert ? .red : .yellow)
            }

            Divider().overlay(.white.opacity(0.1))

            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(accent)
                Text(obd.statusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    obd.isConnected ? obd.disconnect() : obd.startScan()
                } label: {
                    Text(obd.isConnected ? "ОТКЛ." : (obd.isScanning ? "ПОИСК…" : "НАЙТИ ELM"))
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.3)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(accent.opacity(0.22), in: Capsule())
                        .foregroundStyle(.white)
                }
                .disabled(obd.isScanning)
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 26)
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(obd.isOverheating ? Color.red.opacity(0.65) : Color.clear, lineWidth: 1.5)
        )
    }

    private var maps: some View {
        VStack(spacing: 12) {
            pageHeading("Карты", subtitle: "Навигация CarPlay")
            HStack(spacing: 8) {
                mapQuickButton("АЗС", icon: "fuelpump.fill", query: "АЗС")
                mapQuickButton("Мойка", icon: "drop.fill", query: "Автомойка")
                mapQuickButton("СТО", icon: "wrench.and.screwdriver.fill", query: "Автосервис")
            }
            Map(position: $cameraPosition) {
                UserAnnotation()
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(alignment: .bottom) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Maps")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Открыть внешний маршрут")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: "maps://") {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("Открыть", systemImage: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(accent.opacity(0.28), in: Capsule())
                    }
                }
                .padding(12)
                .liquidGlass(cornerRadius: 18)
                .padding(12)
            }
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(glassTint.opacity(0.25), lineWidth: 1))
        }
        .padding(16)
    }

    private func mapQuickButton(_ title: String, icon: String, query: String) -> some View {
        Button {
            let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            if let url = URL(string: "http://maps.apple.com/?q=\(encoded)") {
                UIApplication.shared.open(url)
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .liquidGlass(cornerRadius: 14)
        }
        .buttonStyle(.plain)
    }

    private var media: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeading("Медиасистема", subtitle: "Воспроизведение iPhone")
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color.purple.opacity(0.22))
                        .frame(width: 108, height: 108)
                        .blur(radius: 14)
                    Image(systemName: "waveform.circle.fill")
                        .font(.system(size: 74))
                        .foregroundStyle(.purple.gradient)
                }

                VStack(spacing: 4) {
                    Text(nowPlayingTitle)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    Text(nowPlayingArtist)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.56))
                        .lineLimit(1)
                }

                HStack(spacing: 26) {
                    Button {
                        MPMusicPlayerController.systemMusicPlayer.skipToPreviousItem()
                        syncNowPlaying()
                    } label: {
                        Image(systemName: "backward.fill").font(.system(size: 22))
                    }

                    Button {
                        let player = MPMusicPlayerController.systemMusicPlayer
                        if player.playbackState == .playing {
                            player.pause()
                            isPlayingMedia = false
                        } else {
                            player.play()
                            isPlayingMedia = true
                        }
                        syncNowPlaying()
                    } label: {
                        Image(systemName: isPlayingMedia ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 54))
                            .foregroundStyle(accent)
                    }

                    Button {
                        MPMusicPlayerController.systemMusicPlayer.skipToNextItem()
                        syncNowPlaying()
                    } label: {
                        Image(systemName: "forward.fill").font(.system(size: 22))
                    }
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(26)
            .liquidGlass(cornerRadius: 26)
            Spacer()
        }
        .padding(16)
    }

    private var diagnostics: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    pageHeading("Диагностика", subtitle: "OBD-II · BLE ELM327")
                    Button { showConsole = true } label: {
                        Image(systemName: "terminal")
                            .padding(10)
                            .liquidGlass(cornerRadius: 12)
                    }
                    .buttonStyle(.plain)
                }

                vehicleCard

                if !obd.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ГРАФИК ОБОРОТОВ И ОЖ")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.white.opacity(0.45))

                        Chart(obd.history) { sample in
                            LineMark(
                                x: .value("Время", sample.time),
                                y: .value("ОЖ", sample.coolant)
                            )
                            .foregroundStyle(.orange)
                            .interpolationMethod(.catmullRom)
                        }
                        .frame(height: 110)

                        Chart(obd.history) { sample in
                            AreaMark(
                                x: .value("Время", sample.time),
                                y: .value("RPM", sample.rpm)
                            )
                            .foregroundStyle(accent.opacity(0.25))
                            LineMark(
                                x: .value("Время", sample.time),
                                y: .value("RPM", sample.rpm)
                            )
                            .foregroundStyle(accent)
                            .interpolationMethod(.catmullRom)
                        }
                        .frame(height: 110)
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("ПАРАМЕТРЫ ЭБУ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.45))
                    diagnosticRow("Температура ОЖ", value: obd.coolant.map { "\(Int($0)) °C" } ?? "Нет данных", icon: "thermometer")
                    diagnosticRow("Обороты двигателя", value: obd.rpm.map { "\(Int($0)) об/мин" } ?? "Нет данных", icon: "gauge.with.needle")
                    diagnosticRow("Скорость", value: obd.speedKmh.map { "\(Int($0)) км/ч" } ?? "Нет данных", icon: "speedometer")
                    diagnosticRow("Дроссель", value: obd.throttlePct.map { String(format: "%.1f %%", $0) } ?? "Нет данных", icon: "slider.horizontal.3")
                    diagnosticRow("Напряжение ЭБУ", value: obd.voltage.map { String(format: "%.2f V", $0) } ?? "Нет данных", icon: "bolt")
                    diagnosticRow("Напряжение адаптера", value: obd.adapterVoltage.map { String(format: "%.2f V", $0) } ?? "Нет данных", icon: "car.battery.2")
                }
                .padding(16)
                .liquidGlass(cornerRadius: 24)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("КОДЫ ОШИБОК (DTC)")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Button("Считать") { obd.readDTCs() }
                            .font(.system(size: 11, weight: .semibold))
                        Button("Сбросить") { obd.clearDTCs() }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                    }

                    if obd.dtcCodes.isEmpty {
                        Text("Ошибок не обнаружено")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                    } else {
                        ForEach(obd.dtcCodes) { item in
                            HStack(alignment: .top) {
                                Text(item.code)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.orange)
                                Text(item.description)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                    }
                }
                .padding(16)
                .liquidGlass(cornerRadius: 24)
            }
            .padding(16)
        }
    }

    private var settings: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                pageHeading("Настройки", subtitle: "VAZ DRIVE · v1.3")
                VStack(spacing: 0) {
                    settingRow("Демо-режим", detail: obd.isDemoMode ? "Включён (эмуляция M73)" : "Выключен", icon: "sparkles") {
                        obd.toggleDemoMode()
                    }
                    Divider().overlay(.white.opacity(0.1))
                    settingRow("Подключение OBD", detail: obd.statusText, icon: "antenna.radiowaves.left.and.right") {
                        obd.startScan()
                    }
                    Divider().overlay(.white.opacity(0.1))
                    settingRow("Лог ELM327", detail: "Показать сырые команды TX/RX", icon: "terminal") {
                        showConsole = true
                    }
                    Divider().overlay(.white.opacity(0.1))
                    settingRow("О приложении", detail: "VAZ DRIVE · версия 1.3", icon: "info.circle") {
                        showSafety = true
                    }
                }
                .padding(.horizontal, 15)
                .liquidGlass(cornerRadius: 24)

                VStack(alignment: .leading, spacing: 12) {
                    Text("ПОРОГИ ТРЕВОГ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.45))

                    HStack {
                        Text("Перегрев ОЖ")
                        Spacer()
                        Text("\(Int(obd.overheatThreshold)) °C").monospacedDigit()
                    }
                    .font(.system(size: 12))
                    Slider(value: $obd.overheatThreshold, in: 90...108, step: 1)
                        .tint(.orange)

                    Toggle("Автопереподключение BLE", isOn: $obd.autoReconnect)
                        .font(.system(size: 12))
                        .tint(accent)
                }
                .padding(16)
                .liquidGlass(cornerRadius: 24)

                Text("Для работы с ЭБУ нужен совместимый BLE OBD-II адаптер. Обычные ELM327 Bluetooth Classic на iOS не поддерживаются.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(16)
        }
    }

    private var hudOverlay: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 24) {
                HStack {
                    Text("VAZ DRIVE · HUD")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Button("Закрыть") { showHUD = false }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Spacer()
                Text(obd.speedKmh.map { "\(Int($0))" } ?? "0")
                    .font(.system(size: 118, weight: .thin, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                Text("км/ч")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                HStack(spacing: 36) {
                    VStack {
                        Text(obd.rpm.map { "\(Int($0))" } ?? "—").font(.system(size: 32, weight: .semibold, design: .rounded))
                        Text("об/мин").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                    }
                    VStack {
                        Text(obd.coolant.map { "\(Int($0))°" } ?? "—").font(.system(size: 32, weight: .semibold, design: .rounded)).foregroundStyle(obd.isOverheating ? .red : .orange)
                        Text("ОЖ").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                    }
                }
                Spacer()
            }
            .padding(24)
        }
    }

    private var consoleSheet: some View {
        NavigationStack {
            List(obd.consoleLog.reversed(), id: \.self) { line in
                Text(line)
                    .font(.system(size: 11, design: .monospaced))
            }
            .navigationTitle("Лог ELM327")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { showConsole = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tab("house.fill", "Главная", 0)
            tab("map.fill", "Карты", 1)
            tab("music.note", "Музыка", 2)
            tab("waveform.path.ecg", "Авто", 3)
            tab("slider.horizontal.3", "Ещё", 4)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .liquidGlass(cornerRadius: 25)
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private func syncNowPlaying() {
        let player = MPMusicPlayerController.systemMusicPlayer
        isPlayingMedia = player.playbackState == .playing
        if let item = player.nowPlayingItem {
            nowPlayingTitle = item.title ?? "Без названия"
            nowPlayingArtist = item.artist ?? "Неизвестный исполнитель"
        }
    }

    private func tab(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                selectedTab = index
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(selectedTab == index ? accent : .white.opacity(0.46))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func shortcut(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(color)
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .padding(12)
            .liquidGlass(cornerRadius: 20)
        }
        .buttonStyle(.plain)
    }

    private func metric(_ title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.46)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoCard(_ title: String, value: String, detail: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).foregroundStyle(accent)
            Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.48))
            Text(value).font(.system(size: 15, weight: .semibold))
            Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.42))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .liquidGlass(cornerRadius: 21)
    }

    private func pageHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 29, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.48))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diagnosticRow(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(accent).frame(width: 22)
            Text(title).font(.system(size: 12))
            Spacer()
            Text(value).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75))
        }
    }

    private func settingRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(accent).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.28))
            }
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    func liquidGlass(cornerRadius: CGFloat) -> some View {
        background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    LinearGradient(
                        colors: [Color.white.opacity(0.16), Color.clear, Color.cyan.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }
}
