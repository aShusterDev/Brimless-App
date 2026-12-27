import Foundation
import Testing
@testable import BrimlessCore

@Suite("Brimless Smoke Tests")
struct BrimlessSmokeTests {
    @Test("SystemSafetyGuard blocks /System")
    func blocksSystemRoot() {
        #expect(!SystemSafetyGuard.isSafeToTrash(URL(fileURLWithPath: "/System")))
    }
}
