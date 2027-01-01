# How Ehki works

```
your key → microphone → listener → cleanup → the text field
```

1. **Key.** Ehki watches for the keys you chose. Pressing another key while holding cancels, so Option still types special characters.
2. **Microphone.** Sound is kept in memory only. Recording stops by itself after 5 minutes and keeps what was said.
3. **Listener.** TinyASR always hears first. It decides whether anyone spoke, and its text is the backup if QwenCleo or Cohere 2B fails.
4. **Cleanup.** Fixed rules, no AI: remove fillers such as "اممم", remove a small word repeated by accident, fix spaces, and apply the word list. ميرج becomes merge, and للميرج becomes للـ merge. What you said is never rephrased.
5. **Writing.** Ehki writes straight into the field when the app allows it, and checks that it landed. In browsers, terminals and apps built on Electron it pastes, then puts your old clipboard back when it can.

If the field changed while you spoke, nothing is written there. The text waits on the small pill with a **Copy** button. Ehki never presses Return for you.

## Where things run

TinyASR runs inside Ehki. QwenCleo and Cohere 2B run in helper processes, so a crash there cannot lose your dictation. They start loading when you start speaking, and leave memory after 15 minutes without use. Settings can keep them ready.

## Where things are kept

Everything is in `~/Library/Application Support/Ehki/`: your words, the downloaded models, and your history. History is encrypted with a key in your Keychain. Downloaded models are checked against a fixed checksum before they are used.

## The code

| Folder | What it holds |
| --- | --- |
| `Sources/EhkiCore` | The rules: keys, one dictation from start to end, cleanup, words, where text may go |
| `Sources/EhkiEngines` | The three listeners |
| `Sources/EhkiListener` | The helper process for Cohere 2B |
| `Sources/EhkiLibrary` | Encrypted history |
| `Sources/Ehki` | The app: window, menu bar, pill, microphone, writing |
| `tools/` | The checks behind the numbers in `docs/research` |

## Design notes

These are working notes from building Ehki, kept as they were. Some use its earlier name, Kalam, and some describe plans that later changed.

- [Dictation design](superpowers/specs/2027-01-01-kalam-voice-design.md)
- [Window and meetings design](superpowers/specs/2027-01-01-kalam-interface-and-meetings-design.md)
- [How the listeners were measured](research/2027-01-01-listener-check.md)
- [Other apps compared](research/2027-01-01-alternatives.md)
