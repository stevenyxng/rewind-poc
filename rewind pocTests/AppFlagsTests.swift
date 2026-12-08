import Foundation
import Testing
@testable import rewind_poc

struct AppFlagsTests {
    @Test func parsesAndClamps() {
        #expect(AppFlags(data: [:]) == .defaults)
        #expect(AppFlags(data: ["adsEnabled": true, "rolloutB": 40]) == AppFlags(adsEnabled: true, rolloutB: 40))
        #expect(AppFlags(data: ["rolloutB": 250]).rolloutB == 100)
        #expect(AppFlags(data: ["rolloutB": -5]).rolloutB == 0)
        #expect(AppFlags(data: ["adsEnabled": "yes", "rolloutB": "50"]) == .defaults)
    }

    /// Same vectors as `selfTest()` in dashboard/stats.js.
    @Test func bucketMatchesReferenceValues() {
        #expect(VariantBucket.bucket(uid: "") == 61)
        #expect(VariantBucket.bucket(uid: "a") == 20)
        #expect(VariantBucket.bucket(uid: "abc") == 31)
        #expect(VariantBucket.bucket(uid: "kZ3pQ9xYw2Nf8Lr1sT6vHq0Ue4Bm") == 57)
    }

    @Test func rolloutBounds() {
        let uid = "kZ3pQ9xYw2Nf8Lr1sT6vHq0Ue4Bm"
        #expect(VariantBucket.variant(uid: uid, rolloutB: 0) == VariantBucket.control)
        #expect(VariantBucket.variant(uid: uid, rolloutB: 57) == VariantBucket.control)
        #expect(VariantBucket.variant(uid: uid, rolloutB: 58) == VariantBucket.b)
        #expect(VariantBucket.variant(uid: uid, rolloutB: 100) == VariantBucket.b)
    }
}
