# Third-party work

## Inside the app

The built app carries these licence texts in `Contents/Resources/Licenses`. The build stops if one is missing.

| Work | Licence | How Ehki uses it | Texts |
| --- | --- | --- | --- |
| [TinyASR](https://github.com/dkaraush/tinyasr), by dkaraush, with its [models](https://huggingface.co/TelegramMessenger/TinyASR) | Apache-2.0 | The listener that is always there. Its two C headers are in `Sources/CTinyASR/include`, unchanged, with the licence beside them in `Sources/CTinyASR/LICENSE` | `TinyASR.txt` |
| [Whisper](https://github.com/openai/whisper) tiny, by OpenAI | MIT | TinyASR's language detector is built on its encoder | `Whisper.txt` |
| [Rust's standard library](https://github.com/rust-lang/rust) | MIT or Apache-2.0, with parts under other licences | TinyASR is written in Rust and has no other dependency | `Rust.html` |
| [Silero VAD](https://github.com/snakers4/silero-vad), by the Silero Team | MIT | Finds where speech is, in TinyASR and in [GGUF form by handy-computer](https://huggingface.co/handy-computer/silero-vad-v6.2-gguf) | `Silero VAD.txt` |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) | MIT | Runs QwenCleo and Gemma 4 | `llama.cpp.txt` |
| BoringSSL, cpp-httplib, JSON for Modern C++, Wuffs, xxHash and smaller parts | Apache-2.0, MIT, BSD-2-Clause, public domain | Inside llama.cpp's files | `llama.cpp parts.txt` |
| The web page inside `llama-server`, with about 140 parts such as Svelte, PDF.js and KaTeX | Mostly MIT; also Apache-2.0, ISC, BSD-3-Clause, OFL-1.1 for its fonts, CC BY-NC 4.0 for the llama.cpp logos | Not used: Ehki turns the page off. It is still inside the file | `llama.cpp web page.txt` |
| [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) | MIT | Runs Cohere 2B | `transcribe.cpp.txt` |
| [ggml](https://github.com/ggml-org/ggml) and [miniz](https://github.com/richgel999/miniz) | MIT | Inside transcribe.cpp; ggml is inside llama.cpp too | `ggml.txt`, `miniz.txt` |
| YaRN, tinyBLAS and Arm Optimized Routines | MIT | Inside ggml | `ggml parts.txt` |
| [Sparkle](https://github.com/sparkle-project/Sparkle) | MIT, with parts under BSD-2-Clause, MIT and zlib | Checks for updates and installs them | `Sparkle.txt` |
| [Anarlog](https://github.com/fastrepl/anarlog), by Fastrepl | MIT | Parts of its meeting recorder were adapted: reading the sound of the Mac, and telling headphones from speakers | `Anarlog.txt` |

The llama.cpp logos come from [llama-brand](https://github.com/ggml-org/llama-brand), whose owners also allow passing them on inside software, including for money, to refer to llama.cpp.

## Downloaded when you ask for it

These models are not inside the app. Ehki downloads them from Hugging Face, unchanged, and carries their licence and credits too.

| Model | Made by | Built on | Converted by | Licence | Texts |
| --- | --- | --- | --- | --- | --- |
| QwenCleo | [Mohammed Aly](https://huggingface.co/mohammedaly22/QwenCleo-ASR) | [Qwen3-ASR-1.7B](https://huggingface.co/Qwen/Qwen3-ASR-1.7B), by the Qwen team | [Bluewake Labs](https://huggingface.co/bluewake-labs/QwenCleo-ASR-GGUF) | Apache-2.0 | `QwenCleo-ASR.txt` |
| Cohere 2B | [Cohere and Cohere Labs](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) | | [handy-computer](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf) | Apache-2.0 | `Cohere Transcribe 2.txt` |
| Gemma 4 12B | [Google DeepMind](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) | | Google | [Apache-2.0](https://ai.google.dev/gemma/docs/gemma_4_license) | `Gemma 4.txt` |

## Inside the iPhone and iPad app

It carries TinyASR, Whisper, Rust's standard library, Silero VAD, transcribe.cpp, ggml, miniz and the parts inside ggml from the first table. On the iPads that can run it, it downloads Cohere 2B when you ask, unchanged. Their licences are in the app's `Licenses` folder. And one more:

| Work | Licence | How Ehki uses it | Text |
| --- | --- | --- | --- |
| ios-keyboard-dictation, by Stephan Cilliers | MIT | The keyboard opens the microphone through a hidden web page, the way this project showed | `Phone/Licenses/ios-keyboard-dictation.txt` |

## Only in this repository

`tools/listener-check/twenty-lines.html` quotes lines from ArzEn (Hamed, Vu and Abdennadher, LREC 2020, CC BY-SA 4.0) and Perle `ASR_Code_Switch` (MIT), with punctuation removed. Those lines keep their own licences. The other audio sets used for measuring are credited in `docs/research/2027-01-01-listener-check.md`, and none of their audio is here.

## When a version changes

`scripts/licenses.sh` lists every text and where it comes from. After moving to another llama.cpp, run `tools/notices/llama.sh`, which needs Node. It rebuilds the web page, makes sure it is the one inside `llama-server`, and writes the three texts again. The build refuses texts from another version.
