import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
                return true
            }
        }
        return true
    }
}

@main
struct SweepApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @ViewState private var memoryService = MemoryService()
    @ViewState private var appScanner = AppScannerService()
    @ViewState private var junkCleaner = JunkCleanerService()

    var body: some Scene {
        Window("Sweep", id: "main") {
            ContentView(
                memoryService: memoryService,
                appScanner: appScanner,
                junkCleaner: junkCleaner
            )
            .ignoresSafeArea(.container, edges: .top)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 920, height: 610)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra {
            MenuBarContentView(memoryService: memoryService)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "wind")
                Text("\(memoryService.snapshot.usagePercent)%")
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
