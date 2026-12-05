#if os(iOS)
import Foundation
import GoogleMobileAds

@MainActor
final class AppOpenAdManager: NSObject, FullScreenContentDelegate {
    static let shared = AppOpenAdManager()

    private let adUnitID = "ca-app-pub-3940256099942544/5575463023"
    private var ad: AppOpenAd?
    private var loadTime: Date?
    private var isLoading = false
<<<<<<< HEAD
    private var isShowing = false
=======
    private(set) var isShowing = false
>>>>>>> main
    private var started = false
    private var coldLaunchCompletion: (() -> Void)?

    func startForColdLaunch(canPresent: @escaping () -> Bool, completion: @escaping () -> Void) {
        guard !started else { completion(); return }
        started = true
        MobileAds.shared.start()
        Task {
            await loadAd()
            guard canPresent(), ad != nil else { completion(); return }
            coldLaunchCompletion = completion
            showIfAvailable()
        }
    }

    func showIfAvailable() {
        guard started, !isShowing else { return }
        guard let ad, let loadTime, Date().timeIntervalSince(loadTime) < 4 * 3_600 else {
            self.ad = nil
            self.loadTime = nil
            Task { await loadAd() }
            return
        }
        isShowing = true
        ad.present(from: nil)
    }

    private func loadAd() async {
        guard !isLoading, ad == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let loadedAd = try await AppOpenAd.load(with: adUnitID, request: Request())
            loadedAd.fullScreenContentDelegate = self
            ad = loadedAd
            loadTime = Date()
        } catch {
            print("App open ad failed to load: \(error.localizedDescription)")
        }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        clearAndReload()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("App open ad failed to present: \(error.localizedDescription)")
        clearAndReload()
    }

    private func clearAndReload() {
        ad = nil
        loadTime = nil
        isShowing = false
        let completion = coldLaunchCompletion
        coldLaunchCompletion = nil
        completion?()
        Task { await loadAd() }
    }
}
#endif
