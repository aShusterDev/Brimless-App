import Testing
@testable import BrimlessCore

@Suite("Version Comparison")
struct VersionComparisonTests {
    @Test("Identifies strictly newer semantic and 4-part versions")
    func newerVersionsReturnTrue() {
        #expect(UpdateService.isVersion("2.0.0", newerThan: "1.9.7.5"))
        #expect(UpdateService.isVersion("2.0.1", newerThan: "2.0.0"))
        #expect(UpdateService.isVersion("2.1.0", newerThan: "2.0.9"))
        #expect(UpdateService.isVersion("10.0.0", newerThan: "2.9.9"))
        #expect(UpdateService.isVersion("1.9.7.5", newerThan: "1.9.7.4"))
    }

    @Test("Equal and older versions are never reported as newer")
    func equalAndOlderReturnFalse() {
        #expect(!UpdateService.isVersion("2.0.0", newerThan: "2.0.0"))
        #expect(!UpdateService.isVersion("1.9.7.5", newerThan: "1.9.7.5"))
        #expect(!UpdateService.isVersion("1.9.7.5", newerThan: "2.0.0"))
        #expect(!UpdateService.isVersion("2.0.0", newerThan: "2.0.1"))
        #expect(!UpdateService.isVersion("2.0.9", newerThan: "2.1.0"))
    }

    @Test("Missing version components are treated as zero")
    func missingComponentsTreatedAsZero() {
        #expect(!UpdateService.isVersion("2.0", newerThan: "2.0.0"))
        #expect(!UpdateService.isVersion("2.0.0", newerThan: "2.0"))
        #expect(!UpdateService.isVersion("2", newerThan: "2.0.0.0"))
        #expect(UpdateService.isVersion("2.0.1", newerThan: "2.0"))
        #expect(UpdateService.isVersion("2.0", newerThan: "1.9.9"))
        #expect(!UpdateService.isVersion("2.0", newerThan: "2.0.1"))
    }

    @Test("Non-numeric and malformed version strings never crash")
    func nonNumericInputDoesNotCrash() {
        #expect(!UpdateService.isVersion("", newerThan: ""))
        #expect(!UpdateService.isVersion("abc", newerThan: "def"))
        #expect(!UpdateService.isVersion("abc", newerThan: "1.0.0"))
        #expect(UpdateService.isVersion("1.0.0", newerThan: "abc"))
        #expect(!UpdateService.isVersion("2.0.0-beta.1", newerThan: "2.0.0"))
        #expect(!UpdateService.isVersion("...", newerThan: "0.0.0"))
        #expect(UpdateService.isVersion("2.1.x", newerThan: "2.0.9"))
    }
}
