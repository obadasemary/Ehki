import EhkiCore
import EhkiTranslation
import SwiftUI

extension TranslationEffort {
    var name: LocalizedStringKey {
        switch self {
        case .none: "No thinking"
        case .minimal: "Minimal"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "Very high"
        case .max: "Highest"
        }
    }
}

extension TranslationAccount.Trouble {
    @MainActor func text(for account: TranslationAccount) -> Text {
        let id = account.id
        return switch self {
        case let .download(trouble): trouble.text(id.name, space: account.spaceNeeded.spaceNeeded)
        case .signIn(.declined): Text("ChatGPT was not connected, because it was not allowed in the browser.")
        case .signIn(.planNotShared): Text("Ehki was not allowed to use your ChatGPT plan. Connect again and allow it.")
        case .signIn(.differentAccount): Text("That is a different ChatGPT account. To use it, choose Another account.")
        case .signIn(.offline): Text("There is no internet connection. Try again when you are online.")
        case .signIn(.keyRefused): Text("\(id.name) did not accept this key. Check it and try again. A new key can take a minute to work.")
        #if os(macOS)
        case .signIn(.notInstalled): Text("\(id.name) is not installed on this Mac. Install it, sign in there, then try again.")
        case .signIn(.programSignedOut): Text("\(id.name) is not signed in. Open it in Terminal, sign in there, then try again.")
        #endif
        case .signIn(.tookTooLong) where id == .chatGPT: Text("The sign-in took too long. Try again.")
        case .signIn(.failed) where id == .chatGPT: Text("The sign-in did not work. Try again.")
        case .signIn(.keychain) where id == .chatGPT, .keychain where id == .chatGPT:
            Text("Ehki could not use the Keychain, where the sign-in is kept.")
        case .signIn(.keychain), .keychain: Text("Ehki could not use the Keychain, where the key is kept.")
        case .signIn(.tookTooLong), .signIn(.failed): Text("\(id.name) could not be connected. Try again.")
        case .modelsFailed: Text("The list of models could not be loaded.")
        case .notConfirmed where id == .antigravity:
            Text("Antigravity was disconnected, but Ehki could not check that its saved chats were deleted.")
        case .notConfirmed:
            Text("The sign-in was removed from this Mac, but OpenAI did not confirm it. You can also disconnect Ehki in ChatGPT’s settings.")
        #if !os(macOS)
        default: Text("\(id.name) could not be connected. Try again.")
        #endif
        }
    }
}

extension TranslationProblem {
    func reason(_ asked: TranslatorID) -> LocalizedStringKey {
        switch self {
        case .offline: "Written as spoken: no internet"
        #if os(macOS)
        case .signedOut where asked == .gemma: "Written as spoken: \(asked.name) is not on this Mac"
        #endif
        case .missingNumber: "Written as spoken: a number was missing"
        case .signedOut: "Written as spoken: connect \(asked.name) again"
        case .overLimit: "Written as spoken: \(asked.name) limit reached"
        case .tooSlow: "Written as spoken: \(asked.name) was too slow"
        case .notAllowed: "Written as spoken: \(asked.name) did not allow it"
        case .failed: "Written as spoken: \(asked.name) had a problem"
        case .passwordField: "Written as spoken: password field"
        }
    }
}
