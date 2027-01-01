# Meetings on the Mac: diarizer, listener, notes model

Checked 2027-01-01. No model was run and no weights or audio sets were downloaded. Fetched for the token estimate only: one tokenizer file (12.8 MB) and 1,200 transcript rows of a public MIT-tagged set.

How to read it:
- **UNCONFIRMED** = second-hand, derived, or not tested by anyone I could find.
- "Vendor" = measured by the people who made the model.
- "RT" = times faster than real time.
- DER rows are only comparable when the scoring conditions match. Conditions are given where the source states them; "not stated" means I did not find them.

## 0. Short answers

| Question | Answer | Confidence |
|---|---|---|
| Diarizer | FluidAudio (Apache-2.0) running Nemotron-3-Diarization in Core ML (OpenMDW-1.1) | High on licence, speed and English; no Arabic number exists |
| Listener to test first | Cohere Transcribe 2.0 2B (Apache-2.0) | Medium. Best published open Arabic-English result, but never tested on Egyptian meetings. Compared with QwenCleo later the same day, in the [listener check](../2027-01-01-listener-check.md) |
| Listeners to test beside it | Jais-ASR, QwenCleo, TinyASR, Cohere Nano | They must be compared on the same Egyptian clips |
| Notes with own subscription | ChatGPT through Sign in with ChatGPT, text only | High: official, in preview |
| Notes, local | Gemma 4 12B or Qwen3.5 9B (both Apache-2.0); Jais 3 7B as an Arabic alternative | Low on Egyptian note quality: nobody has published it |
| Battery | No published measurement for an hour of ASR on a Mac | Must be measured |

## 1. Who is speaking (diarization)

### 1.1 Nemotron-3-Diarization (NVIDIA) - recommended model

- Card: https://huggingface.co/nvidia/Nemotron-3-Diarization . Paper: https://arxiv.org/abs/2611.12246 . Released 2026-09-23.
- Weights licence: OpenMDW-1.1, not gated. The text permits dealing in the materials "without restriction"; when redistributing you keep a copy of the agreement and the notices; rights end if you sue claiming the model infringes: https://openmdw.ai/license/1-1/ . Compatible with shipping beside MIT code (my reading, not legal advice).
- 100M parameters, up to **8 speakers**, 10 ms output, chunked so recording length is not limited.
- Labels are in order of arrival ("speaker 1"), not identities.
- Training languages named: English, Mandarin, Hindi, Kannada, Telugu, Bengali, plus multilingual sets. **Arabic is not named and no Arabic DER is published.** The paper mentions licensed audio "in 21 languages" without listing Arabic in what I read.

Vendor DER (collar 0 and overlap included, except where stated; references by forced alignment):

| Set | 30.4 s latency | 1.04 s latency |
|---|---|---|
| AMI, mixed headsets | 9.25 | 9.48 |
| AMI, one distant mic | 11.14 | 12.80 |
| AliMeeting near / far | 6.40 / 10.47 | - |
| DIHARD III, full | 12.73 (1-4 speakers 9.13; 5-9 speakers 27.58) | - |
| NOTSOFAR1 headsets | 6.77 | 7.70 |
| NOTSOFAR1 one distant mic | 11.00 (3-4 speakers 7.94; 5-7 speakers 13.21) | 12.77 |
| CALLHOME part 2 (collar 0.25) | 9.10 | - |

Speaker count correct on NOTSOFAR1: 93.75% headsets, 78.12% one distant mic (30.4 s). At 1.04 s the distant-mic figure drops to 60.62%. So run the **offline setting after the meeting** for the saved transcript; live labels are only provisional.

### 1.2 FluidAudio - recommended library

- https://github.com/FluidInference/FluidAudio . Code Apache-2.0, Swift package, macOS 14+ / iOS 17+, about 3.5k stars, active (pushed 2026-12-29). Diarizer can be taken alone: `from: "0.17.7", traits: ["Diarizer"]`.
- Known issue: BNNS crash on macOS 14. Ehki targets 15+, so it should not apply (UNCONFIRMED).
- Core ML weights: https://huggingface.co/FluidInference/nemotron-3-diarization-coreml . OpenMDW-1.1. The API reports no gate, though FluidAudio's text still says gated. Use v0.17.3 or later for the M3 Neural Engine compile fix (issue 951).

FluidAudio's own figures, AMI mixed headsets, 16 meetings, collar 0, overlap included, on an M5 Pro:

| Preset | DER | Speed | Notes |
|---|---|---|---|
| `fast128` | 9.36 | 546x | 16/16 speaker counts right |
| `offline` | 9.47 | 904x | GPU only |
| `fast32` | 9.53 | 179x | their default |
| `c128-split-w8a8` | 9.63 | 364x | Neural Engine, 95 MB, 100% counts |
| `low` | 9.75 | 31x | live |

Other presets are about 190-198 MB. At 364x an hour takes about 10 s (derived; M5 Pro only).

- Second Core ML port: https://huggingface.co/altic-dev/nemotron-3-diarization-coreml . It warns that plain fp16 **drifts on long audio**: on a 36-minute meeting, 98.4-98.9% frame agreement and one extra speaker. It validated a 36-minute mic track and a 36-minute app-audio track *separately*, at 99.94-100%, which is Ehki's layout. Check the FluidAudio build for drift at 60 minutes.
- Same model without Core ML: transcribe.cpp (MIT, https://github.com/handy-computer/transcribe.cpp ), about 1060-1094x on M4 Max Metal, about 250 MB RSS, Q8 file 108 MB, AMI headset DER 9.78-9.85 (conditions not stated).
- One young runtime covers nearly everything: audio.cpp (Apache-2.0, created 2026-06, https://github.com/0xShug0/audio.cpp ) runs QwenCleo, Cohere 2, Nemotron diarization and TinyASR on Metal.

### 1.3 The alternatives

| Option | Code licence | Weights licence, gating | Size | Limits | DER and conditions | Verdict |
|---|---|---|---|---|---|---|
| FluidAudio, pyannote community-1 offline pipeline | Apache-2.0 | CC-BY-4.0 (older parts MIT / CC-BY-4.0), no gate: https://huggingface.co/FluidInference/speaker-diarization-coreml | 129 MB | Clustering, no fixed limit stated | AMI 10.6 with **0.25 collar, overlap not scored**; 20.3 with no collar and overlap scored (18.3 with slower settings; pyannote itself 17.0); 323x on M5 Pro; 12/16 counts right; about 100-400 MB by batch | Good fallback, and supplies voice embeddings |
| SpeakerKit, https://github.com/argmaxinc/argmax-oss-swift | MIT | CC-BY-4.0, no gate (argmaxinc/speakerkit-coreml) | 33 MB | SpeakerKit macOS 13+, package 14+ | https://www.argmaxinc.com/blog/speakerkit | Good fallback, simplest licence |
| pyannote.audio, https://github.com/pyannote/pyannote-audio | MIT, Python | community-1 CC-BY-4.0, **gated** (automatic approval, token) | 33 MB | Python runtime | No collar: AMI headsets 17.0, AMI distant 19.9, AliMeeting 20.3, CALLHOME 26.7, DIHARD III 20.2, VoxConverse 11.2 | Do not ship; use the Core ML ports |
| Streaming Sortformer | via FluidAudio | v2 CC-BY-4.0; v2.1 NVIDIA Open Model License; **`diar_sortformer_4spk-v1` CC-BY-NC-4.0, avoid** | - | 4 speakers | AMI distant 31.7 in FluidAudio's test; conditions not stated | Superseded |
| LS-EEND | via FluidAudio | MIT | - | 10 speakers | AMI 20.76, CALLHOME 12.11, DIHARD III 19.61; conditions not stated | Only if more than 8 speakers matter |
| sherpa-onnx, https://github.com/k2-fsa/sherpa-onnx | Apache-2.0 | depends on the model chosen | - | Offline; pyannote segmentation plus an embedding model | Not researched in detail | No reason to add a second runtime |
| Apple | system | system | 0 | - | - | **None.** The Speech framework lists SpeechTranscriber, DictationTranscriber and SpeechDetector (voice activity), no diarizer: https://developer.apple.com/documentation/speech |

One model for words and speakers:
- MOSS-Transcribe-Diarize 0.9B (Apache-2.0, 90 minutes in one pass) gives no Arabic number.
- microsoft/VibeVoice-ASR (MIT, 60 minutes in one pass, Arabic listed) is large and I found no Arabic number.
- Worth watching, not choosing.

### 1.4 Does language matter?

- Diarization works on voices, so it transfers between languages, but not perfectly. One study across five languages: the best system ranged from 6.6% DER (English) to 14.3% (Spanish), and it ties weaker languages to scarce training data. Missed speech was the main error: https://arxiv.org/html/2509.26177v1 . **No Arabic in it.**
- WeSpeaker embeddings had the lowest error among those tested in an Arabic speaker-*verification* study (abstract read only): https://etasr.com/index.php/ETASR/article/view/19014 . Related, not proof.
- I found no Arabic meeting DER anywhere.

### 1.5 Two tracks help more than any model

- The mic track is "me" when the user is alone at the Mac, and the system track holds the others. Diarize only the system track.
- If several people share the room, diarize the mic track too.
- Without headphones the others leak into the mic track, so the same sentence can appear twice. Needs echo cancellation or duplicate removal; not covered by any source here.

### 1.6 Recognising a known voice ("this is Ahmed")

Supported in FluidAudio:
- `SpeakerManager.initializeKnownSpeakers`: 256-number WeSpeaker embeddings, match threshold 0.65, needs about 2 s of speech.
- `enrollSpeaker(withAudio:named:)` for Sortformer (their best case) and LS-EEND (weak).
- CAM++ embeddings: beta, 2.85% equal-error rate within AMI meetings, but the **weights licence is "other"** ( https://huggingface.co/FluidInference/campplus-coreml ). Leave it out until cleared.

Suggested design: diarize with Nemotron, average a WeSpeaker embedding per speaker from non-overlapped speech, compare with saved voices, and *suggest* a name for the user to accept. I found no published accuracy for this combination (UNCONFIRMED).

Privacy:
- A saved voice embedding used to identify someone is biometric data. GDPR Art. 9 bars processing it without an exception such as explicit consent: https://gdpr-info.eu/art-9-gdpr/ . Purely personal use is outside GDPR, but work meetings are not purely personal: https://gdpr-info.eu/recitals/no-18/
- Egypt's Law 151/2020 lists biometric data as sensitive and requires explicit consent, with a personal-use exception: https://eg.andersen.com/wp-content/uploads/2026/02/Law-No.-151-of-2020-1.pdf (unofficial translation).
- Illinois BIPA names "voiceprint" and requires a written release: https://www.ilga.gov/legislation/ilcs/ilcs3.asp?ActID=3004&ChapterID=57
- Practical rule: speaker 1/2/3 by default and discarded with the meeting. Saving a voice is a separate opt-in per person, stored only on this Mac, never synced, deletable. "Always me" is the low-risk case. Not legal advice.

## 2. Listeners for an hour of Egyptian Arabic with English

### 2.1 Side by side

| Model | Licence (weights) | Arabic word times | Long audio | English inside Arabic | Speed and memory on a Mac |
|---|---|---|---|---|---|
| **Cohere Transcribe 2.0 2B** | Apache-2.0 | Yes, native; accuracy measured on en/fr/nl only | Auto-split at 35 s or less | Best open result; script not documented | M1 Metal about 16-17x; Q8 2.35 GB, Q4 1.40 GB |
| Cohere 2.0 Nano 450M | Apache-2.0 | Yes, same caveat | Same | About twice the 2B's error | M1 about 43-50x |
| **Jais-ASR** (4B decoder) | Apache-2.0 | None stated | Caller must split | **Documented: `code_switch=True` keeps the original script** | No Mac figure; about 5 GiB at 4-bit |
| **QwenCleo** 1.7B | Apache-2.0 | None; Qwen's aligner has no Arabic | 20 s windows, 2 s overlap | Project test: 10/17 terms in Latin | About 3.1 GB (project test) |
| **TinyASR** | Apache-2.0 since 2026-12-29 | Yes | Built for it, 2-3 MiB audio memory | Arabic pack has no English; project test 0/17 Latin | On M5 Pro with 4 threads: about 155x in its GitHub README, about 120x on its Hugging Face page; 120-302 MB |
| Whisper large-v3 / turbo | MIT | Yes | 30 s windows | Weak | turbo 1.6 GB |
| Nemotron 3.5 streaming 0.6B | OpenMDW-1.1 | Not checked | Streaming | Not published | Core ML port exists |
| Apple | system | - | - | **SpeechTranscriber has no Arabic; DictationTranscriber has ar-SA only** | - |

Apple's lists, queried on this Mac on macOS 26.7.3 (macOS 27 not checked):
- SpeechTranscriber, 30: de-AT de-CH de-DE en-AU en-CA en-GB en-IE en-IN en-NZ en-SG en-US en-ZA es-CL es-ES es-MX es-US fr-BE fr-CA fr-CH fr-FR it-CH it-IT ja-JP ko-KR pt-BR pt-PT yue-CN zh-CN zh-HK zh-TW. **No Arabic.**
- DictationTranscriber, 54: the same 30 plus **ar-SA** ca-ES cs-CZ da-DK el-GR fi-FI he-IL hi-IN hr-HR hu-HU id-ID ms-MY nb-NO nl-BE nl-NL pl-PL ro-RO ru-RU sk-SK sv-SE th-TH tr-TR uk-UA vi-VN. No Egyptian.

 NVIDIA Parakeet v3 and Canary have no Arabic results in Cohere's tables. Voxtral Realtime has an Arabic variant with no licence tag, so skip it.

### 2.2 Published error rates

**Egyptian only.** These sets use different text cleaning, so compare inside a block, not across blocks.

| Set | Result (WER %) | Source |
|---|---|---|
| QwenCleo author's own 3,699 clips | **QwenCleo 19.85** (code-switched 20.75); a Whisper code-switch tune 37.98; Nemotron 3.5 0.6B 38.04; Qwen3-ASR 41.51; Cohere 03-2026 53.20; Whisper large-v3 63.94. **Cohere 2.0, Jais-ASR and TinyASR were not tested** | https://huggingface.co/mohammedaly22/QwenCleo-ASR |
| Casablanca, Egypt row | Whisper large-v3 59.11 raw, 48.95 after text cleaning | https://arxiv.org/abs/2410.04527 |
| ArzEn test (Egyptian-English interviews) | Whisper large-v2 53.9; Google USM 47.9; best tuned small model 37.9 | https://arxiv.org/abs/2506.22143 |
| 300 hard Egyptian-English clips, cloud APIs | ElevenLabs Scribe v2 13.1; OpenAI gpt-4o-transcribe 45.9; Azure 54.6; Google Chirp 3 59.7 | https://arxiv.org/abs/2605.19069 |

That last paper also shows WER overstates quality gaps about 3 times, because it punishes writing "deadline" as "ديدلاين". **Score meaning and script separately.**

**Arabic in general.** The leaderboard average covers six sets. Its "Casablanca" column averages **eight dialects, not Egyptian**.

| Model | Average | Casablanca (8 dialects) |
|---|---|---|
| Cohere 2.0 2B | 19.96 | 42.42 |
| Cohere 2.0 Nano | 22.29 | 47.53 |
| Jais-ASR | 22.85 | 46.56 |
| Cohere Arabic 07-2026 | 24.19 per Cohere, 25.87 per IFM | 49.71 per IFM |
| Qwen3-ASR 1.7B | 33.36 | 64.47 |
| Whisper large-v3 | 36.86 | 71.81 |

Sources: https://arxiv.org/abs/2612.19230 and https://huggingface.co/IFM/Jais-ASR . Sirocco-ASR scores 19.34 but is CC-BY-NC, so not usable.

**Arabic-English code-switching (SwitchLingua), measured by Cohere:** Cohere 2B **21.02**; Cohere 03-2026 41.75; Nano 42.45; Nemotron 30B 42.65; Musci 46.20; Qwen3-ASR 1.7B 52.10; Whisper large-v3 72.11. APIs: MAI 10.93, Scribe v3 14.95, gpt-transcribe 19.50. Same paper. QwenCleo and Jais-ASR are absent. SwitchLingua's Arabic is not stated to be Egyptian in what I read.

**Conflict to respect:** in Ehki's own 7-clip test TinyASR beat QwenCleo, the opposite of what the published numbers suggest. Seven clips from one speaker is small, but it shows that leaderboards do not settle this.

### 2.3 Notes per model

**Cohere Transcribe 2.0** - https://huggingface.co/CohereLabs/cohere-transcribe-2.0 , https://cohere.com/blog/transcribe-2
- Punctuation always on, word times from the same pass, verbatim or clean mode, works as a stand-alone aligner. So it could also time QwenCleo's text (UNCONFIRMED for Arabic).
- No diarization, no streaming, **no custom word list**.
- Let it detect the language. That cut WER by 5.83 points on Arabic-English and 2.30 on dialectal Arabic. Merge pieces shorter than 4 s first.
- "We did not explicitly train for code-switching." Whether English comes out in Latin letters inside Arabic is **not stated; measure it**.
- Far-field: 13.26 WER on CHiME-6, 6.52 on AMI (English).
- No loop detector in transcribe.cpp: a looping piece stops at 512 tokens with `OUTPUT_TRUNCATED`. Treat that flag as "retry this piece".
- Runs in transcribe.cpp (MIT, Swift bindings), llama.cpp, FluidAudio Core ML and others. Peak memory on CPU: 2B Q8 2.35-2.65 GB, Q4 1.47-1.78 GB. On Metal, process memory looks small (90-290 MB) because weights sit in GPU or mapped memory; plan for about the file size plus 0.25 GB (derived).
- An hour on an M1 is about 3.7 minutes, or 1.3 for Nano (derived from short-clip speed).
- It replaces `cohere-transcribe-arabic-07-2026`, which is real (Apache-2.0, gated) but has no word times, is "inconsistent" on code-switched audio and "eager to transcribe, even non-speech": https://huggingface.co/blog/CohereLabs/cohere-transcribe-arabic-07-2026-release

**Jais-ASR** - https://huggingface.co/IFM/Jais-ASR , https://huggingface.co/IFM/Jais-ASR-GGUF
- Egyptian setting (`EG`), a documented code-switch mode, and an explicit "no speech" answer (`refused=True`). On paper the best fit for the dialect.
- Costs: needs a **forked llama.cpp plus a patch**; 3.29-6.71 GB files; 4.69-7.55 GiB GPU memory; examples stop at 256 tokens per piece; no word times stated.
- Published WER was run with `code_switch=False`, so the mode Ehki would use has no number.

**QwenCleo** - https://github.com/MohammedAly22/qwencleo-asr
- Trained on "hundreds of hours of Egyptian podcast speech". Card warns that other dialects and **noisy far-field audio may degrade**.
- Qwen3-ForcedAligner covers 11 languages, **not Arabic**: https://github.com/QwenLM/Qwen3-ASR . Without word times, text can only be matched to speakers piece by piece, so cut pieces at speaker changes.

**Egyptian Whisper fine-tune** - https://huggingface.co/mohammedaly22/whisper-large-v3-turbo-egyptian-code-switching
- Tagged MIT, but trained on a set tagged GPL (https://huggingface.co/datasets/MohamedRashad/arabic-english-code-switching ), so its status is unclear. No WER on its card.
- It is by QwenCleo's author, whose table lists a "Whisper Large-v3 Turbo (FT)" at 50.83. Probably this model (UNCONFIRMED). Either way QwenCleo beats it, so there is no reason to add it.

**TinyASR** - https://github.com/dkaraush/tinyasr , https://huggingface.co/TelegramMessenger/TinyASR
- Code and weights were GPL-3.0 until commit ded454f (2026-12-29). In issue 143 the owner says contributors agreed; two had not confirmed publicly. Use only weights published after the change.
- Arabic WER 5.0 on FLEURS, 6.2 on Common Voice 17: read speech. **No dialect or code-switch figure.**
- Long files: issue 107 loses speech after a pause (fixed in 82df8aa, merged 2027-01-01); issue 108 drops minority-language parts when languages mix; issue 176 is a security audit with a heap overflow and session memory growth of about 230 MB per hour of silence. Repo created 2026-11-09. Pin a commit at or after 82df8aa and retest.
- English WER rose from 8.4 clean to 27.4 with a far mic and 32.3 with babble at 5 dB (issue 135).

### 2.4 Invented text on silence, and loops

- About 1% of Whisper transcriptions contained whole invented phrases, more often with long pauses: https://arxiv.org/abs/2402.08021
- Share of non-speech clips where text was written. The two sources score differently:

| Model | Cohere's paper (language auto / given) | Hush-Bench card |
|---|---|---|
| Cohere 2.0 2B | 0.00 / 0.46 | - |
| Cohere Nano | 0.61 / 0.76 | - |
| Qwen3-ASR 1.7B | **0.00 / 96.97** | 0.0 (auto) |
| Whisper large-v3 | 32.63 / 42.64 | 71 |
| Nemotron 3.5 0.6B | - | 0.0 |

  Hush-Bench: https://huggingface.co/datasets/udgamlabs/hush-bench (CC0 clips, usable as a test).
- **Risk for QwenCleo:** it is a Qwen3-ASR fine-tune and its card recommends the "Arabic" hint or none. On non-speech the base model goes from 0 to 97% when given a language. QwenCleo itself was not measured. Use no hint, or never send it non-speech.
- **Voice detection in front fixes most of it.** With Silero VAD every model on Hush-Bench dropped to 1.8% or less. In another study it cut detected hallucinations from 21.3% to 0.2% and WER from 104.8 to 8.0: https://arxiv.org/abs/2501.11378 . It costs careful models a little (Qwen3-ASR 8.1 to 10.1).
- WhisperX reports that cutting at pauses and merging to about 30 s improves quality over sliding windows, which drift and repeat: https://arxiv.org/abs/2303.00747
- Hallucination also occurs on real speech, and the best detectors reach only 53.1% F1: https://arxiv.org/abs/2606.23048 . Keep the audio playable from every line.

Suggested pipeline: voice detection per track, cut at pauses and speaker changes into 4-30 s pieces, transcribe each piece independently, flag pieces that are truncated, repeat an n-gram, or have impossible words per second, retry once, and mark the rest as unclear.

## 3. Battery and energy

**I found no published measurement of energy for an hour of ASR on a Mac.** What exists:
- WhisperKit's "1.5 W to 0.3 W" line describes an earlier Apple transformer example, not Whisper, and it is power, not energy: https://arxiv.org/html/2507.10860v1
- The Neural Engine is often, not always, more efficient than the GPU: https://arxiv.org/abs/2611.19101 (not speech).
- TinyASR states its energy is unmeasured. Blog claims of "no battery drain" give no numbers.

Measure: unplugged, fixed brightness, one public one-hour file; record `powermetrics` CPU+GPU+ANE power times duration, plus battery percent before and after, against an idle hour. Compare live with transcribe-after-the-meeting, and Neural Engine with GPU diarization. `powermetrics` values are estimates, so use them to compare, not as absolutes.

Derived expectation (UNCONFIRMED): the after-meeting path is short bursts (seconds to diarize, minutes to transcribe). Recording itself and a long notes prompt may matter as much.

## 4. From an hour of transcript to notes

### 4.1 How big is it?

- Egyptian speech rate: 2.86 words per second in Casablanca ( https://arxiv.org/abs/2410.04527 ), so about 10,300 words if nobody ever pauses. With pauses, assume 7,000-9,000.
- Tokens per word: **about 1.7** on 300 public Egyptian-English sentences (4,626 words, 27% containing Latin letters) with the Qwen3.5 tokenizer. This is my estimate from a small re-implementation, one tokenizer and curated sentences.
- So 12,000-15,000 tokens of speech, plus line ID, time and speaker on 600-900 lines at about 12 tokens each (7,000-11,000).
- **Plan for 20,000-26,000 tokens per hour**, and leave 32,000-40,000 of context with instructions and output.

### 4.2 Local models

| Model | Licence | Context | File size | Notes |
|---|---|---|---|---|
| Gemma 4 12B | Apache-2.0 | 256K | Q8 12.67 GB | Arabic general-task score 62.8 (AraGen), highest of this group |
| Gemma 4 E4B | Apache-2.0 | 128K | - | 48.8 |
| Gemma 4 26B-A4B | Apache-2.0 | 256K | Q4 about 17 GB | For 32 GB and up |
| Qwen3.5 9B | Apache-2.0 | 262K | Q4 5.68 GB | 55.7; best Arabic long-context score here (68.0) |
| Qwen3.6 35B-A3B | Apache-2.0 | 262K | Q4 about 22 GB | For 48 GB |
| Jais 3 7B | Apache-2.0 | 512K | Q4 5.59 GB, Q8 9.57 GB | 55.0; Arabic long-context 65.0; on closed-book trivia it invents less (68.3 vs 17.1 for Gemma 12B, 4.4 for Qwen 9B), which is **not** a test of faithfulness to a transcript |
| Command R7B Arabic | **CC-BY-NC-4.0** | - | - | Not usable |
| Apple on-device model | system | **4,096 tokens** | 0 | **Arabic not supported** |

- Cards: https://huggingface.co/google/gemma-4-12B-it , https://huggingface.co/Qwen/Qwen3.5-9B , https://huggingface.co/Qwen/Qwen3.6-35B-A3B , https://huggingface.co/IFM/Jais-3-7B-GGUF , https://huggingface.co/CohereLabs/c4ai-command-r7b-arabic-02-2025
- All Arabic scores come from the **Jais card, so they are vendor-run**, on full-precision models. None tests Egyptian meeting notes.
- Jais's card says always use high reasoning effort with at least 32,768 output tokens, which means slow notes on a laptop. Ehki already saw it answer or alter text during cleanup.
- Apple: 4K window confirmed by an Apple engineer ( https://developer.apple.com/forums/thread/833642 ); language list has no Arabic even in version 27 ( https://support.apple.com/en-us/121115 ). The 32K cloud figure is from a forum user only.
- RAM: weights plus context memory, plus the listener if both are loaded. Unload the listener first. Suggested starting points (UNCONFIRMED): 16 GB Mac, Qwen3.5 9B or Jais 3 7B at 4-bit; 24-32 GB, Gemma 4 12B; 48 GB, a 26B-35B mixture model. **I found no published time or memory figure for a 25,000-token Arabic prompt on these Macs.**

### 4.3 The user's own subscription or key

| Provider | Subscription inside Ehki | Clean alternative |
|---|---|---|
| **OpenAI** | **Officially offered** to open-source and locally run apps, in preview; paid or remote apps must apply | API key |
| **Google** | Changed on 2026-11-30, see below; grey for a notes app | Paid Gemini API key |
| **Anthropic** | Not through Ehki's own login; only the user's own unmodified Claude Code | API key |

**OpenAI** - https://developers.openai.com/siwc/token-sharing-open-source
- Responses API with `store:false` and `stream:true`. No `temperature`, `max_output_tokens`, `truncation` or `previous_response_id`.
- Audio, file upload and transcription are **not** covered, so only the text transcript leaves the Mac.

**Anthropic** - https://code.claude.com/docs/en/legal-and-compliance
- Third-party developers may not offer Claude.ai login or route requests through users' plan credentials.
- It does not stop a user signing in to the unmodified Claude Code themselves. Products that run Claude Code fall under the Commercial Terms. Ehki must never touch the credentials.

**Google** - https://antigravity.google/terms , https://antigravity.google/docs/faq
- **`docs/plan.md` line 83 is out of date here.** It cites a forum reply of 2026-10-19 saying no. The terms were rewritten about 2026-11-30 and now permit running the unmodified Antigravity through a third-party interface (Agent Client Protocol), as a tool, or headless (`agy -p`). Dated by https://9to5google.com/2026/11/30/google-antigravity-terms-account-bans/
- Still forbidden: using its tokens outside the official runtime, or using it as a "raw model proxy for an external agent loop or inference backend". Sending transcripts for summary may look like that (my reading; UNCONFIRMED).
- By default Google uses Antigravity interactions to improve products, and staff may read them. That is unsuitable for meetings unless the user opts out.
- The AI Ultra sign-in pilot covers listed coding agents only and ends 2027-01-09: https://aistudio.google.com/docs/google-ai-plan-in-other-apps
- Gemini API: the **free tier trains on content and may be human-reviewed; the paid tier does not train**. EEA, Swiss and UK users must be on the paid tier: https://ai.google.dev/gemini-api/terms

### 4.4 Keeping notes honest

Evidence:
- MeetingProbe, 1,049 failures from three assistants: overconfident paraphrase 27.3%, invented counts 16.9%, **wrong speaker 16.0%**, tentative talk reported as a decision 13.4%, **invented or over-specified action items 10.4%**: https://arxiv.org/html/2608.20392v1
- About 23% of GPT-4 dialogue summaries had inconsistencies: https://arxiv.org/abs/2406.03487
- Extracting facts first, then writing, cut hallucination by 2 of 5 points: https://arxiv.org/abs/2509.15901
- Linking each phrase to its source: readers answered correctly on hallucinated passages 70% of the time, against 12.5% without links (clinical summaries, not meetings): https://arxiv.org/html/2409.13099
- Summary quality can look fine over a bad transcript: systems above 50% WER scored near ones at 11% ( https://arxiv.org/html/2507.18161v2 ). **Good-looking notes do not prove a good transcript.**

Recommended method:
1. Give every line a fixed ID, time and speaker.
2. First pass extracts facts, decisions and actions as structured items, each with line IDs and a short exact quote.
3. Code drops any item whose ID does not exist or whose quote is not on that line.
4. A decision needs a line where it is agreed; otherwise label it "discussed". An action's owner and date must each have a line; otherwise leave them blank.
5. Write the notes only from surviving items. Click a point to hear the audio.
6. Optionally ask a second time whether the lines support the point. A valid pointer is not proof of support.

Claude's API has built-in citations that guarantee valid pointers and accept one block per transcript line. It is API-only and cannot be combined with structured outputs: https://platform.claude.com/docs/en/build-with-claude/citations . The method above works with every provider, so build that.

## 5. What gets worse in real meetings, and how to test

### 5.1 Evidence

- **Distance:** Nemotron's DER rises from 6.77 to 11.00 (NOTSOFAR1) and 9.25 to 11.14 (AMI) going from headsets to one distant mic.
- **Number of people:** 9.13 for 1-4 speakers, 27.58 for 5-9 (DIHARD III).
- **One mic, real meetings:** the NOTSOFAR-1 winner had 22.2% speaker-attributed WER with one channel and 10.8% with several; the baseline had 41.4% and 28.3%: https://arxiv.org/html/2501.17304v2
- **Lower DER does not always mean better final text** (same source). Measure words-with-speaker, not DER alone.
- **Overlap:** none of these listeners separates two voices at once, so overlapped words will be lost or given to one person. Separate mic and system tracks avoid this between the user and everyone else. I found no figure for overlapped Egyptian-English speech.
- **Code-switching:** see 2.2.

### 5.2 Public test material

Licence tags come from the hosting page. Use all of these for local testing only; do not put them in the repo.

| Set | What it gives | Licence |
|---|---|---|
| Perle-ai/ASR_Code_Switch | 300 Egyptian-English clips, 27% of words with Latin letters. **Best first test**, but chosen to be the hardest clips, so its error rate is not typical. Natural or scripted speech: UNCONFIRMED | MIT, open: https://huggingface.co/datasets/Perle-ai/ASR_Code_Switch |
| ArzEn | 12 h Egyptian-English interviews, real conversation, about 64% of utterances switch | Cleaned copy tagged CC-BY-SA-4.0 by the re-uploader: https://huggingface.co/datasets/marioraafat10/arzen-clean ; confirm with the original |
| ZAEBUC (speech) | **Closest to real meetings:** 14 role-played Zoom meetings, 2 students and an interlocutor plus a moderator, 12 h, English, MSA, Gulf and some Egyptian (the mixed part is mostly Gulf with English) | Free through a form at http://www.zaebuc.org ; corpus licence UNCONFIRMED. The MIT licence covers the code, and the CC BY on arXiv covers the paper |
| Casablanca | 8 dialects including Egyptian TV; only 72 code-switched Egyptian segments | CC-BY-NC-ND-4.0, open: https://huggingface.co/datasets/UBC-NLP/Casablanca |
| Mixat | Emirati-English, not Egyptian | One copy CC-BY-NC-SA-4.0; the original shows no tag |
| SwitchLingua | Arabic-English among 8 pairs | CC-BY-NC-4.0, gated |
| MGB-3 | Egyptian YouTube | Licence not found |
| InfoBayAI Arabic meeting set | Real Arabic meetings | CC-BY-4.0 tag, gated; quality not checked |
| AMI | 100 h English meetings, headset and distant mics | CC-BY-4.0: https://huggingface.co/datasets/edinburghcstr/ami |
| NOTSOFAR | English meetings, 3-7 people | CC-BY-4.0: https://huggingface.co/datasets/microsoft/NOTSOFAR |
| Hush-Bench | Silence, noise, music | CC0 |

Order: Perle (words and script), ArzEn (conversation), ZAEBUC (meetings), Hush-Bench (silence), AMI/NOTSOFAR (checks the diarizer port against published numbers). For a 60-minute test, join ZAEBUC or AMI sessions. For two tracks, play one speaker as "mic" and the mix of the others as "system".

## 6. Licence verdicts for an MIT app

| Part | Verdict |
|---|---|
| FluidAudio, TinyASR (after 2026-12-29), audio.cpp, sherpa-onnx code | Apache-2.0: fine, keep licence and notices |
| SpeakerKit, transcribe.cpp, pyannote.audio code | MIT: fine |
| Nemotron-3-Diarization weights | OpenMDW-1.1: fine, include the agreement and notices |
| pyannote community-1 and WeSpeaker weights | CC-BY-4.0: fine with visible credit |
| Cohere 2.0, Jais-ASR, QwenCleo, Gemma 4, Qwen3.5/3.6, Jais 3 weights | Apache-2.0: fine |
| Sortformer v1, Sirocco-ASR, Command R7B Arabic | Non-commercial: avoid |
| CAM++ Core ML, Voxtral Arabic | Unclear: avoid until cleared |

Models keep their own licences; the MIT licence covers only Ehki's code. Download weights on first use and show the licence beside each.

## 7. Measure before trusting

1. Same Egyptian-English clips through Cohere 2B, Cohere Nano, Jais-ASR (`code_switch=True`), QwenCleo (no hint) and TinyASR: WER, meaning score, and share of English terms in Latin letters.
2. Arabic word-time accuracy for Cohere and TinyASR, checked by hand on a few minutes.
3. Diarization on Arabic for a full 60 minutes: speaker count, labels staying stable, drift, and leakage between tracks.
4. Final words-with-correct-speaker rate, with and without overlap.
5. Text written during silence, noise and music, with voice detection on and off.
6. Energy and heat for one hour, live against after-the-meeting.
7. Time and peak memory for notes from a 25,000-token Arabic transcript on 16 GB and 32 GB.
8. Notes: share of points with a valid quote, share truly supported, wrong owners, missed decisions.
9. Voice recognition: false matches between similar voices, across different microphones.

## 8. Not covered

- sherpa-onnx diarization figures and its models' licences.
- Apple's Arabic speech support on macOS 27.
- No dataset audio was listened to.
- QwenCleo, Jais-ASR and Cohere were compared only through their own publishers' numbers here. Cohere and QwenCleo were run on the same clips later the same day, in the [listener check](../2027-01-01-listener-check.md).
