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

    @ViewState private var appSettings = AppSettingsService()
    @ViewState private var quickScanService = QuickScanService()
    @ViewState private var memoryService = MemoryService()
    @ViewState private var appScanner = AppScannerService()
    @ViewState private var softwareUpdater = SoftwareUpdaterService()
    @ViewState private var junkCleaner = JunkCleanerService()
    @ViewState private var updateService = UpdateService()
    @ViewState private var actionHUD = ActionHUDService()
    @ViewState private var holidayController = HolidayController()

    var body: some Scene {
        Window("Brimless", id: "main") {
            ContentView(
                appSettings: appSettings,
                quickScanService: quickScanService,
                memoryService: memoryService,
                appScanner: appScanner,
                softwareUpdater: softwareUpdater,
                junkCleaner: junkCleaner,
                updateService: updateService,
                actionHUD: actionHUD
            )
            .environment(holidayController)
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
            }
        }

        Window("About Brimless", id: "about") {
            AboutView(updateService: updateService)
                .environment(holidayController)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        Window("Software Update", id: "updates") {
            UpdateSheetView(updateService: updateService)
                .environment(holidayController)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuBarContentView(
                settings: appSettings,
                memoryService: memoryService,
                softwareUpdater: softwareUpdater,
                junkCleaner: junkCleaner,
                updateService: updateService
            )
        } label: {
            menuBarLabel
        }
        .menuBarExtraStyle(.window)
    }

    @ViewBuilder
    private var menuBarLabel: some View {
        let snap = memoryService.snapshot
        let pressureColor: Color = {
            switch snap.pressure {
            case .normal: return BrimTheme.mint
            case .warning: return Color.orange
            case .critical: return Color.red
            }
        }()
        let tintAlert = appSettings.pressureColorAlert && snap.pressure != .normal
        let alertNSColor: NSColor? = tintAlert
            ? (snap.pressure == .critical ? NSColor.systemRed : NSColor.systemOrange)
            : nil

        HStack(spacing: 4) {
            BrimlessMenuBarIcon(alertNSColor: alertNSColor)
            switch appSettings.displayStyle {
            case .percent:
                Text("\(snap.usagePercent)%")
                    .monospacedDigit()
                    .foregroundStyle(tintAlert ? pressureColor : .primary)
            case .free:
                Text(ByteFormat.memoryString(snap.availableBytes))
                    .monospacedDigit()
                    .foregroundStyle(tintAlert ? pressureColor : .primary)
            case .dot:
                MenuBarStatusDot(pressure: snap.pressure)
            case .iconOnly:
                EmptyView()
            }
        }
    }
}
