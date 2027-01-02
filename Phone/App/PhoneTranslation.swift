import EhkiCore
import EhkiTranslation
import UIKit

extension Translation {
    static func onThisPhone(_ place: PhonePlace) -> Translation {
        let sheet = SignInSheet()
        let chatGPT = ChatGPT(addresses: place.chatGPT, secret: place.signInSecret)
        let translation = Translation(ways: [.chatGPT: .browser(chatGPT)], defaults: place.defaults) { await sheet.show($0) }
        sheet.onStop = { [weak translation] in translation?.cancelConnecting(because: $0) }
        for account in translation.accounts { account.onSignInEnd = { sheet.close() } }
        return translation
    }

    func startOnThisPhone(_ place: PhonePlace) async {
        let isNew = !accounts.contains(where: \.hasConnectedBefore)
        if isNew, UIApplication.shared.isProtectedDataAvailable { try? place.signInSecret.delete() }
        await start()
    }

    func waitUntilSignedIn() async {
        for account in accounts { await account.waitUntilDone() }
    }
}

extension AppModel {
    func write(inEnglish: Bool) {
        guard !inEnglish || translation.chosen.isReady else { return navigation.go(to: .settings) }
        translation.isOn = inEnglish
    }

    func manageUsage() {
        UIApplication.shared.open(ChatGPTAddresses.usage)
    }
}
