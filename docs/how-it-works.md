# How Ehki works

```
your key → microphone → listener → cleanup → (English, if you turned it on) → the text field
```

1. **Key.** Ehki watches for the keys you chose. Pressing another key while holding cancels, so Option still types special characters.
2. **Microphone.** Sound is kept in memory only. Recording stops by itself after 5 minutes and keeps what was said.
3. **Listener.** TinyASR always hears first. It decides whether anyone spoke, and its text is the backup if QwenCleo or Cohere 2B fails.
4. **Cleanup.** Fixed rules, no AI: remove fillers such as "اممم", remove a small word repeated by accident, fix spaces, and apply the word list. ميرج becomes merge, and للميرج becomes للـ merge. Numbers joined by نقطة, دوت, point or dot become digits: ثمانية عشر نقطة ثلاثة نقطة واحد is written 18.3.1. What you said is never rephrased here.
5. **English, only if you turned it on.** Text with Arabic in it goes to ChatGPT with instructions to translate it and never to answer it. Ehki waits about 10 seconds, a little more for long text. Any problem means the text from step 4 is written, and the pill says why. Esc stops it.
6. **Writing.** Ehki writes straight into the field when the app allows it, and checks that it landed. In browsers, terminals and apps built on Electron it pastes, then puts your old clipboard back when it can.

If the field changed while you spoke, nothing is written there. The text waits on the small pill with a **Copy** button. Ehki never presses Return for you.

## Where things run

TinyASR runs inside Ehki. QwenCleo and Cohere 2B run in helper processes, so a crash there cannot lose your dictation. They start loading when you start speaking, and leave memory after 15 minutes without use. Settings can keep them ready.

## Where things are kept

Everything is in `~/Library/Application Support/Ehki/`: your words, the downloaded models, and your history. History is encrypted with a key in your Keychain. If you connect ChatGPT, its sign-in is one item in your Keychain and nowhere else. Downloaded models are checked against a fixed checksum before they are used.

## Connecting ChatGPT

Ehki opens OpenAI's page in your browser and listens for the answer on `127.0.0.1` only, for up to 5 minutes. It follows OpenAI's [rules for open-source apps](https://developers.openai.com/siwc/token-sharing-open-source/sign-in): a one-time code with PKCE, a checked identity, and an app ID that OpenAI issues to you, so there is no shared key in this repository. Ehki never reads the sign-in of another app.

**Disconnect** removes the tokens from the Keychain and asks OpenAI to end the session. The app ID and a random number for this Mac stay, so connecting again does not register Ehki twice.

Another service can be added by writing one more `TranslationService`.

The Numbers page is counted from that history each time, and no total is stored. [How each number is counted](numbers.md).

## The code

| Folder | What it holds |
| --- | --- |
| `Sources/EhkiCore` | The rules: keys, one dictation from start to end, cleanup, words, where text may go |
| `Sources/EhkiEngines` | The three listeners |
| `Sources/EhkiListener` | The helper process for Cohere 2B |
| `Sources/EhkiLibrary` | Encrypted history |
| `Sources/EhkiTranslation` | ChatGPT: sign-in, Keychain, the translation request |
| `Sources/Ehki` | The app: window, menu bar, pill, microphone, writing |
| `tools/` | The checks behind the numbers in `docs/research` |

## Design notes

These are working notes from building Ehki, kept as they were. Some use its earlier name, Kalam, and some describe plans that later changed.

- [Dictation design](superpowers/specs/2027-01-01-kalam-voice-design.md)
- [Window and meetings design](superpowers/specs/2027-01-01-kalam-interface-and-meetings-design.md)
- [How the listeners were measured](research/2027-01-01-listener-check.md)
- [Other apps compared](research/2027-01-01-alternatives.md)
