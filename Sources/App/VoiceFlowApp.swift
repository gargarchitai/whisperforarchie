import SwiftUI

/// App entry point.
///
/// VoiceFlow is a menu-bar "agent" (no Dock icon — see `LSUIElement` in
/// project.yml). The `AppDelegate` owns the shared `AppState` and bootstraps
/// it once at launch so the global hotkey is armed immediately, before the
/// menu is ever opened.
@main
struct VoiceFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(state: delegate.state)
        } label: {
            MenuBarLabel(state: delegate.state)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Owns the app-wide state and performs one-time startup work.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = AppState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.bootstrap()
    }
}

/// The icon shown in the menu bar. It reacts to `AppState` so it can pulse
/// while recording.
private struct MenuBarLabel: View {
    @ObservedObject var state: AppState

    var body: some View {
        Image(systemName: state.menuBarSymbolName)
    }
}
