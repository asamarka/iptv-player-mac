import AppKit
import SwiftUI

@main
struct IPTVPlayerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("IPTV Player") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 520)
        }
        .defaultSize(width: 1400, height: 800)
        .commands {
            CommandMenu("Channels") {
                Button("Next Channel") { model.zap(+1) }
                    .keyboardShortcut(.downArrow, modifiers: .command)
                Button("Previous Channel") { model.zap(-1) }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                Divider()
                Button(model.selectedChannel.map { model.isFavorite($0) } == true ? "Remove from Favorites" : "Add to Favorites") {
                    if let c = model.selectedChannel { model.toggleFavorite(c) }
                }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(model.selectedChannel == nil)
                Divider()
                Button("Reload Playlist") { Task { await model.reload() } }
                    .keyboardShortcut("r", modifiers: .command)
            }
            CommandGroup(after: .sidebar) {
                Button("Toggle Channel List") { model.toggleChannelList() }
                    .keyboardShortcut("l", modifiers: .command)
                Button(model.showInfoBar ? "Hide Info Bar" : "Show Info Bar") { model.showInfoBar.toggle() }
                    .keyboardShortcut("i", modifiers: .command)
            }
        }

        Settings {
            SetupView(isOnboarding: false)
                .environment(model)
                .frame(width: 620)
                .padding(24)
        }
    }
}

/// Makes `swift run` / the bare executable behave like a normal app (Dock icon, menu bar, focus),
/// and quits when the window is closed.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
