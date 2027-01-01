# Ehki

Hold a key, speak Egyptian Arabic or English, release, and the text lands where your cursor is. Everything runs on your Mac.

Early version. Apple silicon, macOS 15 or later.

## Use it

- Hold **Option**, speak, release.
- Double-tap it to keep listening without holding; press once to stop.
- In Settings, choose any key or several together, and whether to hold them, press once or press twice.
- **Esc** cancels.

Two models can listen. Switch between them from the menu bar at any time:

| | TinyASR | QwenCleo |
| --- | --- | --- |
| Download | None, built in | 2.5 GB |
| Punctuation | Yes | No |
| English words inside Arabic | Through the word list (ميرج becomes merge) | By itself |
| Memory while working | Small | About 3 GB |

Add names and terms of your own on the Words page.

## Privacy

Dictation audio is never saved to a file or sent. The last dictation stays in memory until the next one, or 5 minutes, for Undo and Retry.
History keeps only text, encrypted on your Mac, and you can turn it off. The network is used only to download QwenCleo, when you ask for it.

## Build it

You need Xcode 26 and Rust.

```
make engines   # builds TinyASR, downloads llama.cpp, checks both
make app       # build/Ehki.app
make test
```

`EHKI_TEAM=<your team ID> make app` signs with your own Developer ID certificate. Without one, macOS asks for the permissions again after
every build.

## Built on

[TinyASR](https://github.com/dkaraush/tinyasr) (Apache-2.0), [QwenCleo-ASR](https://huggingface.co/bluewake-labs/QwenCleo-ASR-GGUF)
(Apache-2.0), [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT), [Silero VAD](https://github.com/snakers4/silero-vad) (MIT).
