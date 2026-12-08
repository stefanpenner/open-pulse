import SwiftUI
import UIKit

/// Single app-scoped owner for `SessionViewModel` so CoreBluetooth state restoration
/// (`bluetooth-central`) and background `LiveActivityIntent` wakes work even when
/// SwiftUI has not mounted `ContentView`, and multi-window scenes share one BLE link.
@MainActor
final class OpenPulseAppDelegate: NSObject, UIApplicationDelegate {
    let sessionViewModel = SessionViewModel()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        sessionViewModel.onLinkReadyForIntents = {
            SessionActionBridge.shared.drainPending()
        }
        if AppPreferences.hasCompletedOnboarding() {
            SessionActionBridge.shared.bind(sessionViewModel)
        }
        return true
    }
}

@main
struct OpenPulseApp: App {
    @UIApplicationDelegateAdaptor(OpenPulseAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView(vm: appDelegate.sessionViewModel)
                .preferredColorScheme(.dark)
        }
    }
}
