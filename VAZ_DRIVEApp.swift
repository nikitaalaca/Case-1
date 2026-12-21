import SwiftUI

@main
struct VAZ_DRIVEApp: App {
    @StateObject private var bluetooth = BluetoothOBDManager()

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(bluetooth)
                .preferredColorScheme(.dark)
        }
    }
}
