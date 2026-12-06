import Foundation

/// Operator-controlled settings from the `config/app` document, set from the ops dashboard.
nonisolated struct AppFlags: Equatable, Sendable {
    /// Global kill switch for app-open ads.
    var adsEnabled: Bool
    /// Percent of users (0–100) assigned to variant B.
    var rolloutB: Int

    static let defaults = AppFlags(adsEnabled: false, rolloutB: 0)

    init(adsEnabled: Bool, rolloutB: Int) {
        self.adsEnabled = adsEnabled
        self.rolloutB = min(max(rolloutB, 0), 100)
    }

    /// Missing or mistyped fields fall back to the defaults.
    init(data: [String: Any]) {
        let rollout = (data["rolloutB"] as? NSNumber)?.intValue ?? Self.defaults.rolloutB
        self.init(adsEnabled: data["adsEnabled"] as? Bool ?? Self.defaults.adsEnabled, rolloutB: rollout)
    }
}

/// Sticky A/B assignment from the user id. `dashboard/stats.js` uses the same hash.
nonisolated enum VariantBucket {
    static let control = "control"
    static let b = "B"

    /// 32-bit FNV-1a of the UTF-8 bytes, mod 100.
    static func bucket(uid: String) -> Int {
        var hash: UInt32 = 0x811C_9DC5
        for byte in uid.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 0x0100_0193
        }
        return Int(hash % 100)
    }

    static func variant(uid: String, rolloutB: Int) -> String {
        bucket(uid: uid) < rolloutB ? b : control
    }
}
