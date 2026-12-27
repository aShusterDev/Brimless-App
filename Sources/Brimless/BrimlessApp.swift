import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var pendingDroppedAppURL: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep HTTP cache ultra-lean (1 MB RAM, 0 disk) so GitHub/Sparkle/Homebrew API lookups never bloat memory
        URLCache.shared = URLCache(memoryCapacity: 1 * 1024 * 1024, diskCapacity: 0)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.isFileURL }) else { return }
        Task { @MainActor in
            Self.pendingDroppedAppURL = url
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
                break
            }
            NotificationCenter.default.post(
                name: .brimlessInspectDroppedApp,
                object: nil,
                userInfo: ["url": url]
            )
        }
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

public struct BrimlessApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    public init() {}

    @ViewState private var appSettings = AppSettingsService()
    @ViewState private var quickScanService = QuickScanService()
    @ViewState private var memoryService = MemoryService()
    @ViewState private var systemHealth = SystemHealthService()
    @ViewState private var startupService = StartupItemsService()
    @ViewState private var appScanner = AppScannerService()
    @ViewState private var softwareUpdater = SoftwareUpdaterService()
    @ViewState private var junkCleaner = JunkCleanerService()
    @ViewState private var bigFilesService = BigFilesService()
    @ViewState private var historyService = CleanupHistoryService()
    @ViewState private var updateService = UpdateService()
    @ViewState private var actionHUD = ActionHUDService()
    @ViewState private var holidayController = HolidayController()
    @ViewState private var menuBarController: MenuBarController?

    public var body: some Scene {
        Window("Brimless", id: "main") {
            ContentView(
                appSettings: appSettings,
                quickScanService: quickScanService,
                memoryService: memoryService,
                systemHealth: systemHealth,
                startupService: startupService,
                appScanner: appScanner,
                softwareUpdater: softwareUpdater,
                junkCleaner: junkCleaner,
                bigFilesService: bigFilesService,
                historyService: historyService,
                updateService: updateService,
                actionHUD: actionHUD
            )
            .environment(holidayController)
            .preferredColorScheme(.dark)
            .ignoresSafeArea(.container, edges: .top)
            .onAppear {
                junkCleaner.historyService = historyService
                appScanner.historyService = historyService
                bigFilesService.historyService = historyService
                startupService.historyService = historyService
                updateService.checkOnLaunchSilently()
                systemHealth.configureHighRAMAction {
                    Task { await memoryService.flushMemory() }
                }
                let healthRef = systemHealth
                let settingsRef = appSettings
                memoryService.onSnapshotUpdated = { [weak healthRef, weak settingsRef] snap in
                    guard let healthRef, let settingsRef else { return }
                    healthRef.evaluateMemoryPressure(snap, alertsEnabled: settingsRef.highRamAlertEnabled)
                }
                if menuBarController == nil {
                    menuBarController = MenuBarController(
                        settings: appSettings,
                        memoryService: memoryService,
                        systemHealth: systemHealth,
                        softwareUpdater: softwareUpdater,
                        junkCleaner: junkCleaner,
                        updateService: updateService
                    ) { windowID in
                        openWindow(id: windowID)
                        NSApp.activate(ignoringOtherApps: true)
                    }

                    // Staggered, low-priority initial status refresh so all sidebar badges
                    // (Apps count, Startup active count, Junk size, Software Updater checkmark/amber dot)
                    // are populated automatically without stalling launch.
                    Task {
                        try? await Task.sleep(for: .milliseconds(600))
                        if startupService.items.isEmpty && !startupService.isScanning {
                            await startupService.scanAndWait()
                        }
                        if appScanner.apps.isEmpty && !appScanner.isScanning {
                            await appScanner.scanInstalledAppsAndWait()
                        }
                        if junkCleaner.groups.isEmpty && !junkCleaner.isScanning {
                            await junkCleaner.scanAndWait()
                        }
                        if softwareUpdater.lastChecked == nil && !softwareUpdater.isChecking {
                            await softwareUpdater.checkForAppUpdatesAndWait()
                        }
                    }
                }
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
                Button("Check for Updates…") {
                    openWindow(id: "updates")
                    NSApp.activate(ignoringOtherApps: true)
                    Task { await updateService.checkForUpdates(silent: false) }
                }
            }

            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                    NotificationCenter.default.post(
                        name: .brimlessNavigate,
                        object: nil,
                        userInfo: ["destination": SidebarDestination.settings.rawValue]
                    )
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(after: .sidebar) {
                Button("Toggle Sidebar") {
                    NotificationCenter.default.post(name: .toggleBrimlessSidebar, object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option])

                Divider()

                ForEach(Array(SidebarDestination.mainNavItems.enumerated()), id: \.element.id) { index, dest in
                    Button(dest.rawValue) {
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                        NotificationCenter.default.post(
                            name: .brimlessNavigate,
                            object: nil,
                            userInfo: ["destination": dest.rawValue]
                        )
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
        }

        Window("About Brimless", id: "about") {
            AboutView(updateService: updateService)
                .environment(holidayController)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        Window("Software Update", id: "updates") {
            UpdateSheetView(updateService: updateService)
                .environment(holidayController)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}
