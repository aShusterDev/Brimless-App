import Foundation
import Testing
@testable import BrimlessCore

@Suite("Startup Items")
struct StartupItemsTests {
    @Test("Login Items shortcut uses the public macOS System Settings URL scheme")
    func loginItemsSettingsURLIsValidPublicScheme() {
        let url = StartupItemsService.loginItemsSettingsURL
        #expect(url.scheme == "x-apple.systempreferences")
        #expect(url.absoluteString == "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
    }
}
