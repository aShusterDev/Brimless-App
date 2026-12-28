import Foundation
import Sparkle
import Testing
@testable import BrimlessCore

@Suite("Sparkle Update Error Handling")
struct UpdateErrorTests {
    @Test("Treats Sparkle SUNoUpdateError (1001) as up-to-date rather than an error")
    func recognizesNoUpdateError() {
        let noUpdate = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue))
        #expect(UpdateService.isNoUpdateError(noUpdate))

        let realError = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.appcastError.rawValue))
        #expect(!UpdateService.isNoUpdateError(realError))
    }

    @Test("Maps offline, timeout, feed-unreachable, and signature errors to friendly user copy")
    func mapsErrorsToFriendlyCopy() {
        // Direct offline error
        let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        let offlineMsg = UpdateService.friendlyErrorMessage(for: offline)
        #expect(offlineMsg.localizedCaseInsensitiveContains("offline"))
        #expect(!offlineMsg.contains("NSURLError"))

        // Offline error wrapped inside Sparkle SUAppcastError
        let wrappedOffline = NSError(
            domain: SUSparkleErrorDomain,
            code: Int(SUError.appcastError.rawValue),
            userInfo: [NSUnderlyingErrorKey: offline]
        )
        #expect(UpdateService.friendlyErrorMessage(for: wrappedOffline).localizedCaseInsensitiveContains("offline"))

        // Timeout
        let timeout = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        #expect(UpdateService.friendlyErrorMessage(for: timeout).localizedCaseInsensitiveContains("timed out"))

        // Unreachable appcast feed (e.g. HTTP 404 or parse issue)
        let feedError = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.appcastError.rawValue))
        let feedMsg = UpdateService.friendlyErrorMessage(for: feedError)
        #expect(feedMsg.localizedCaseInsensitiveContains("update feed"))
        #expect(feedMsg.localizedCaseInsensitiveContains("GitHub Releases"))

        // Signature failure stays explicit about safety
        let sigError = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.signatureError.rawValue))
        let sigMsg = UpdateService.friendlyErrorMessage(for: sigError)
        #expect(sigMsg.localizedCaseInsensitiveContains("signature"))
    }
}
