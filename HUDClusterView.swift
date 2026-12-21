import SwiftUI

struct HUDClusterView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @EnvironmentObject private var gps: GPSLocationManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var mirrored = false

    private let accent = Color(red: 0.0, green: 0.48, blue: 1.0)

    var body: some View {
        let bg = scheme == .dark ? Color.black : Color(red: 0.96, green: 0.97, blue: 0.99)
        ZStack {
            bg.ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(obd.isConnected ? .green : (obd.isDemoMode ? accent : .orange)).frame(width: 8, height: 8)
                        Text(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO M73" : "OFFLINE"))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7).flatCard(cornerRadius: 999)

                    Spacer()
                    Text("HUD · ВАЗ 2114")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()

                    Button { mirrored.toggle() } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right.and.arrow.left")
                            .font(.system(size: 13, weight: .semibold)).padding(9).flatCard(cornerRadius: 999)
                    }.buttonStyle(.plain)

                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold)).padding(9).flatCard(cornerRadius: 999)
                    }.buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                HStack(spacing: 14) {
                    gaugeCard(title: "СКОРОСТЬ OBD", value: "\(Int(obd.speedKmh ?? 0))", unit: "GPS: \(Int(gps.speedKmh)) км/ч", progress: (obd.speedKmh ?? 0) / 200.0)
                    gaugeCard(title: "ПЕРЕДАЧА", value: obd.estimatedGear, unit: "\(Int(obd.rpm ?? 0)) RPM", progress: (obd.rpm ?? 0) / 7000.0)
                }
                .padding(.horizontal, 16)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    hudChip("ОЖ", obd.coolant.map { "\(Int($0))°C" } ?? "—")
                    hudChip("ВОЛЬТ", (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "—")
                    hudChip("ДРОС.", obd.throttlePct.map { "\(Int($0))%" } ?? "—")
                    hudChip("MAP", obd.mapKpa.map { "\(Int($0))" } ?? "—")
                    hudChip("УОЗ", obd.timingAdvanceDeg.map { String(format: "%.1f°", $0) } ?? "—")
                    hudChip("MAF", obd.mafGs.map { String(format: "%.1f", $0) } ?? "—")
                }
                .padding(.horizontal, 16)

                Spacer()
            }
            .padding(.top, 14)
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
        }
    }

    private func gaugeCard(title: String, value: String, unit: String, progress: Double) -> some View {
        let clamped = min(max(progress, 0), 1)
        return VStack(spacing: 8) {
            Text(title).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 10)
                Circle()
                    .trim(from: 0.14, to: 0.14 + 0.72 * clamped)
                    .stroke(accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .animation(.easeOut(duration: 0.2), value: clamped)
                VStack(spacing: 0) {
                    Text(value).font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(unit).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            .frame(height: 140)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .flatCard(cornerRadius: 24)
    }

    private func hudChip(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .flatCard(cornerRadius: 16)
    }
}
