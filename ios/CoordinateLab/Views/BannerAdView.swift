import GoogleMobileAds
import SwiftUI

struct BannerAdView: UIViewRepresentable {
    private var adUnitID: String {
#if DEBUG
        // Google 官方測試橫幅，避免開發與測試期間產生無效流量。
        "ca-app-pub-3940256099942544/2435281174"
#else
        "ca-app-pub-2325415022637360/5652268577"
#endif
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = adUnitID
        banner.load(Request())
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {}
}
