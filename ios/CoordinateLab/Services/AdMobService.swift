import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

@MainActor
final class AdMobService: ObservableObject {
    static let shared = AdMobService()

    @Published private(set) var canRequestAds = false
    @Published private(set) var privacyOptionsRequired = false
    @Published private(set) var consentErrorMessage: String?

    private var isPreparing = false
    private var hasStartedSDK = false

    private init() {}

    func prepare() {
        guard !isPreparing else { return }
        isPreparing = true

        let configuration = MobileAds.shared.requestConfiguration
        configuration.setPublisherFirstPartyIDEnabled(false)
        configuration.publisherPrivacyPersonalizationState = .disabled
        configuration.maxAdContentRating = .general
        configuration.ageRestrictedTreatment = .unspecified

        let parameters = RequestParameters()
        Task {
            do {
                try await ConsentInformation.shared.requestConsentInfoUpdate(with: parameters)
                updatePrivacyOptionsRequirement()
                try await ConsentForm.loadAndPresentIfRequired(from: nil)
                consentErrorMessage = nil
            } catch {
                consentErrorMessage = error.localizedDescription
            }

            updatePrivacyOptionsRequirement()
            isPreparing = false
            startSDKIfPermitted()
        }
    }

    func presentPrivacyOptions() {
        ConsentForm.presentPrivacyOptionsForm(from: nil) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                self.consentErrorMessage = error?.localizedDescription
                self.updatePrivacyOptionsRequirement()
                self.startSDKIfPermitted()
            }
        }
    }

    private func startSDKIfPermitted() {
        guard ConsentInformation.shared.canRequestAds else {
            canRequestAds = false
            return
        }

        guard !hasStartedSDK else {
            canRequestAds = true
            return
        }

        hasStartedSDK = true
        MobileAds.shared.start { [weak self] _ in
            Task { @MainActor in
                self?.canRequestAds = true
            }
        }
    }

    private func updatePrivacyOptionsRequirement() {
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }
}
