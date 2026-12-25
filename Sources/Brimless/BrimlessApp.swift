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
struct BrimlessApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    @ViewState private var memoryService = MemoryService()
    @ViewState private var appScanner = AppScannerService()
    @ViewState private var junkCleaner = JunkCleanerService()
    @ViewState private var updateService = UpdateService()

    var body: some Scene {
        Window("Brimless", id: "main") {
            ContentView(
                memoryService: memoryService,
                appScanner: appScanner,
                junkCleaner: junkCleaner,
                updateService: updateService
            )
            .ignoresSafeArea(.container, edges: .top)
            .onAppear {
                updateService.checkOnLaunchSilently()
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 940, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {}

            CommandGroup(replacing: .appInfo) {
                Button("About Brimless") {
                    openWindow(id: "about")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }

            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                    Task { await updateService.checkForUpdates(presentSheet: true) }
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])
            }
        }

        Window("About Brimless", id: "about") {
            AboutView(updateService: updateService)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuBarContentView(
                memoryService: memoryService,
                updateService: updateService
            )
        } label: {
            HStack(spacing: 4) {
                BrimlessMenuBarIcon()
                Text("\(memoryService.snapshot.usagePercent)%")
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
