import AppKit
import SwiftUI

@main
struct DeskPalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            CharacterMenu(model: appDelegate.model)
        } label: {
            Image(nsImage: BearIcon.menuBarImage())
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Info.plist の LSUIElement と同じ効果。swift run で .app にせず起動したときのため
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
    }
}
