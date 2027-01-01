# Third-party work

| Work | Licence | How Ehki uses it |
| --- | --- | --- |
| [TinyASR](https://github.com/dkaraush/tinyasr) | Apache-2.0 | Built into the app. Its two C headers are in `Sources/CTinyASR/include` |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) | MIT | In the app, runs QwenCleo |
| [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) | MIT | In the app, runs Cohere 2B |
| [Sparkle](https://github.com/sparkle-project/Sparkle) | MIT | In the app, checks for updates and installs them |
| [Silero VAD](https://github.com/snakers4/silero-vad) | MIT | In the app, finds where speech is |
| [QwenCleo-ASR](https://huggingface.co/bluewake-labs/QwenCleo-ASR-GGUF) | Apache-2.0 | Downloaded when asked for |
| [Cohere Transcribe 2](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf) | Apache-2.0 | Downloaded when asked for |

The built app carries the full licence texts in `Contents/Resources/Licenses`.

`tools/listener-check/twenty-lines.html` quotes lines from ArzEn (Hamed, Vu and Abdennadher, LREC 2020, CC BY-SA 4.0) and Perle `ASR_Code_Switch` (MIT), with punctuation removed. Those lines keep their own licences. The other audio sets used for measuring are credited in `docs/research/2027-01-01-listener-check.md`, and none of their audio is here.
