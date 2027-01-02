import AuthenticationServices
import EhkiTranslation
import UIKit

@MainActor
final class SignInSheet: NSObject, ASWebAuthenticationPresentationContextProviding {
    var onStop: (SignInProblem?) -> Void = { _ in }
    private var session: ASWebAuthenticationSession?

    func show(_ page: URL) {
        let session = ASWebAuthenticationSession(url: page, callbackURLScheme: nil) { [weak self] _, error in
            let wasClosed = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            Task { @MainActor in self?.stopped(wasClosed ? nil : .failed) }
        }
        session.presentationContextProvider = self
        self.session = session
        if !session.start() { stopped(.failed) }
    }

    func close() {
        session?.cancel()
        session = nil
    }

    private func stopped(_ problem: SignInProblem?) {
        guard session != nil else { return }
        session = nil
        onStop(problem)
    }

    func presentationAnchor(for _: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.lazy.compactMap(\.keyWindow).first ?? scenes.first.map(ASPresentationAnchor.init(windowScene:)) ?? ASPresentationAnchor()
    }
}
