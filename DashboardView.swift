import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @State private var selectedTab = 0

    private let blue = Color(red: 0.30, green: 0.64, blue: 1.0)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Color(red: 0.035, green: 0.05, blue: 0.085),
                                        Color(red: 0.07, green: 0.085, blue: 0.13)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()

                VStack(spacing: 16) {
                    header
                    if geo.size.width > geo.size.height {
                        HStack(alignment: .top, spacing: 16) {
                            mainPanel.frame(maxWidth: .infinity)
                            sidePanel.frame(width: geo.size.width * 0.34)
                        }
                    } else {
                        ScrollView {
                            VStack(spacing: 14) {
                                mainPanel
                                sidePanel
                            }
                        }
                    }
                    tabBar
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
        }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 10) {
                Image(systemName: "steeringwheel").font(.system(size: 24, weight: .semibold)).foregroundStyle(blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text("VAZ DRIVE").font(.system(size: 17, weight: .bold, design: .rounded)).tracking(1.2)
                    Text("2114 • M73 ITELMA").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.48))
                }
            }
            Spacer()
            HStack(spacing: 7) {
                Circle().fill(obd.isConnected ? .green : .orange).frame(width: 7, height: 7)
                Text(obd.isConnected ? "ELM ПОДКЛЮЧЁН" : "НЕТ ПОДКЛЮЧЕНИЯ")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.72))
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(.white.opacity(0.07), in: Capsule())
        }
    }

    private var mainPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                    Text(Date.now.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 34, weight: .light, design: .rounded))
                }
                Spacer()
                Image(systemName: "car.side.fill").font(.system(size: 42)).foregroundStyle(blue.opacity(0.9))
            }

            HStack(spacing: 12) {
                quickTile("Карты", icon: "map.fill", tint: .cyan)
                quickTile("Музыка", icon: "music.note", tint: .purple)
                quickTile("Диагностика", icon: "waveform.path.ecg", tint: .green)
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("АВТОМОБИЛЬ").font(.system(size: 11, weight: .bold)).tracking(1.1).foregroundStyle(.white.opacity(0.48))
                    Spacer()
                    Text(obd.isConnected ? "LIVE DATA" : "ДЕМО-ДАННЫЕ")
                        .font(.system(size: 9, weight: .bold)).foregroundStyle(obd.isConnected ? .green : .orange)
                }
                HStack(alignment: .center, spacing: 12) {
                    metric("Температура", value: obd.coolant.map { "\(Int($0))°" } ?? "—", icon: "thermometer")
                    metric("Обороты", value: obd.rpm.map { "\(Int($0))" } ?? "—", icon: "gauge.with.needle")
                    metric("Напряжение", value: obd.voltage.map { String(format: "%.1f V", $0) } ?? "—", icon: "bolt.fill")
                }
                HStack {
                    Label(obd.statusText, systemImage: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.56))
                    Spacer()
                    Button(obd.isScanning ? "ПОИСК…" : "НАЙТИ ELM") { obd.startScan() }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 13).padding(.vertical, 9)
                        .background(blue.opacity(0.22), in: Capsule())
                        .foregroundStyle(blue)
                        .disabled(obd.isScanning)
                }
            }
            .padding(17)
            .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 22))
        }
    }

    private var sidePanel: some View {
        VStack(spacing: 12) {
            sideCard("Быстрый доступ", subtitle: "Функции автомобиля", icon: "square.grid.2x2.fill") {
                sideRow("Параметры двигателя", "engine.combustion")
                sideRow("Ошибки ЭБУ", "exclamationmark.triangle")
                sideRow("История поездок", "point.topleft.down.to.point.bottomright.curvepath")
                sideRow("Обслуживание", "wrench.and.screwdriver")
            }
            sideCard("Медиасистема", subtitle: "Управление воспроизведением", icon: "hifispeaker.fill") {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 10).fill(.purple.opacity(0.22))
                        .frame(width: 46, height: 46)
                        .overlay(Image(systemName: "waveform").foregroundStyle(.purple))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Сейчас играет").font(.system(size: 12, weight: .semibold))
                        Text("Управление через iOS").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                    }
                    Spacer()
                    Image(systemName: "play.fill").foregroundStyle(.white.opacity(0.8))
                }
            }
            Text("Не управляйте экраном во время движения.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tab("house.fill", "Домой", 0)
            tab("map", "Карты", 1)
            tab("music.note", "Музыка", 2)
            tab("car.side", "Авто", 3)
            tab("gearshape", "Ещё", 4)
        }
        .padding(.vertical, 11)
        .background(.white.opacity(0.065), in: Capsule())
    }

    private func tab(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                Text(title).font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(selectedTab == index ? blue : .white.opacity(0.48))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func quickTile(_ title: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .padding(13)
        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 18))
    }

    private func metric(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(blue)
            Text(value).font(.system(size: 20, weight: .semibold, design: .rounded)).minimumScaleFactor(0.7).lineLimit(1)
            Text(title).font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sideCard<Content: View>(_ title: String, subtitle: String, icon: String,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: icon).foregroundStyle(blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.system(size: 9)).foregroundStyle(.white.opacity(0.42))
                }
            }
            content()
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 20))
    }

    private func sideRow(_ title: String, _ icon: String) -> some View {
        HStack {
            Image(systemName: icon).frame(width: 18).foregroundStyle(.white.opacity(0.6))
            Text(title).font(.system(size: 11, weight: .medium))
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.25))
        }
        .padding(.vertical, 4)
    }
}
