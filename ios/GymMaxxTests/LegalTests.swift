#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

/// The privacy policy's own facts: who publishes Bruut, and no link until
/// the owner gives the hosted address (Settings and the paywall show the
/// policy in the app until then).
@MainActor
@Suite("Legal")
struct LegalTests {
    @Test func thePublisherIsTheCompany() {
        #expect(Legal.entity == "CXC Studio")
    }

    @Test func aPlaceholderAddressIsNeverOpened() {
        if Legal.privacyPolicyURLString.hasPrefix("https://") {
            #expect(Legal.privacyURL?.scheme == "https")
        } else {
            #expect(Legal.privacyURL == nil)
        }
    }
}
#endif
