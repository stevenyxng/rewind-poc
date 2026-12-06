import Foundation
import UIKit
import FirebaseAnalytics
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

/// Ops-dashboard backend: flags and A/B variant from Firestore `config/app`, each session uploaded
/// to Storage and `sessions`, and live presence in `presence/<uid>`.
///
/// The variant is decided once per launch from the user id and `rolloutB`, so the UI never switches
/// mid-session; `adsEnabled` updates live. Only call when Firebase is configured.
@MainActor
enum Experiment {
    static let defaultVariant = VariantBucket.control
    static let usageFolder = "usage"
    private static let configPath = "config/app"

    /// Where this launch's config came from ("remote", or "default" if Firestore wasn't reached).
    private static var configSource = "default"
    private static var flagsListener: ListenerRegistration?

    private static var build: String {
        #if DEBUG
        "debug"
        #else
        "release"
        #endif
    }

    static func loadConfig() async -> (flags: AppFlags, variant: String) {
        let loaded = await withTimeout(seconds: 3) { () -> (AppFlags, String)? in
            let user = try await signedInUser()
            let snapshot = try await Firestore.firestore().document(configPath).getDocument()
            guard let data = snapshot.data() else { return nil }
            let flags = AppFlags(data: data)
            return (flags, VariantBucket.variant(uid: user.uid, rolloutB: flags.rolloutB))
        }
        let (flags, variant) = loaded ?? (AppFlags.defaults, defaultVariant)
        configSource = loaded == nil ? "default" : "remote"
        Analytics.setUserProperty(variant, forName: "variant")
        return (flags, variant)
    }

    /// Calls `onChange` whenever an operator edits `config/app`.
    static func listenFlags(_ onChange: @escaping @MainActor (AppFlags) -> Void) {
        flagsListener?.remove()
        flagsListener = Firestore.firestore().document(configPath).addSnapshotListener { snapshot, _ in
            guard let data = snapshot?.data() else { return }
            let flags = AppFlags(data: data)
            Task { @MainActor in onChange(flags) }
        }
    }

    static func log(_ name: String, _ parameters: [String: Any]) {
        Analytics.logEvent(name, parameters: parameters)
    }

    /// Uploads one session to `usage/<uid>/<ms since 1970>.json` and the `sessions` collection,
    /// finishing even if the app is backgrounded.
    static func upload(_ summary: [String: Any], variant: String) {
        let now = Date()
        var record = summary
        record["variant"] = variant
        record["config_source"] = configSource
        record["ended_at"] = ISO8601DateFormatter().string(from: now)
        record["app_version"] = AppModel.version

        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "usage-upload")
        Task {
            defer { UIApplication.shared.endBackgroundTask(backgroundTask) }
            do {
                let user = try await signedInUser()
                record["uid"] = user.uid

                var document = record
                document["build"] = build
                document["created_at"] = FieldValue.serverTimestamp()
                Firestore.firestore().collection("sessions").addDocument(data: document, completion: nil)

                let data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
                let name = "\(Int(now.timeIntervalSince1970 * 1000)).json"
                let ref = Storage.storage().reference(withPath: "\(usageFolder)/\(user.uid)/\(name)")
                let metadata = StorageMetadata()
                metadata.contentType = "application/json"
                _ = try await ref.putDataAsync(data, metadata: metadata)
                print("Usage uploaded: \(ref.fullPath)")
            } catch {
                print("Usage upload failed: \(error)")
            }
        }
    }

    /// Marks this user active or idle on the dashboard's live view.
    static func setPresence(active: Bool, screen: String, variant: String) {
        Task {
            guard let user = try? await signedInUser() else { return }
            Firestore.firestore().document("presence/\(user.uid)").setData([
                "active": active,
                "screen": screen,
                "variant": variant,
                "app_version": AppModel.version,
                "build": build,
                "last_seen": FieldValue.serverTimestamp(),
            ], merge: true, completion: nil)
        }
    }

    private static func signedInUser() async throws -> User {
        if let user = Auth.auth().currentUser { return user }
        return try await Auth.auth().signInAnonymously().user
    }

    /// nil if `operation` throws or takes longer than `seconds`.
    private static func withTimeout<T: Sendable>(seconds: Double,
                                                 _ operation: @escaping @Sendable () async throws -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { try? await operation() }
            group.addTask {
                try? await Task.sleep(for: .seconds(seconds))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
