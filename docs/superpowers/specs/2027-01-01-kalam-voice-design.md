# Ehki design: phase 1 (voice), and the shape of what follows

Date: 2027-01-01. Status: approved by Obada ("start"), 2027-01-01. Background and measurements: `docs/plan.md`.

## Intent

Obada speaks Egyptian Arabic mixed with English all day, mostly to AI tools and to colleagues. Ehki lets a person hold a key, speak
naturally, and get finished text at the cursor. The voice work happens on the Mac. Turning the text into English is a separate,
optional step, done by whichever AI account the person already has. It should feel close to Estarsel, be open source, and have a
clean codebase, which LocalScribe is not.

**Goals of phase 1**
- Hold, speak, release, and the text is there, in native apps, Electron apps and browsers.
- English words come out in English letters inside Arabic text.
- Useful after a small download. The large model is optional.
- Permissions are granted once and survive updates.

**Not in phase 1:** translation, AI accounts, History, live text while speaking, Windows, syncing between computers, payments.

**Would make it a failure**
- It types something the person did not say. This is the worst case, worse than a misspelled word.
- It loses what was said.
- Audio leaves the Mac.

## Decisions

| Decision | By | Choice |
| --- | --- | --- |
| Platforms | Obada | Mac only |
| Release | Obada | Open source |
| Accounts | Obada | People use their own subscriptions, as T3 Code does, each integration on or off, with a choice of model |
| Freedom | Obada | The person chooses which model listens, and whether the text is written as spoken or goes on to a translator |
| Engines | Obada | QwenCleo and TinyASR both ship as a choice; Jais translates offline |
| Recordings | Obada | No more test recordings; 01 to 07 are the test set |
| Start point | Proposed | New app; LocalScribe as reference |
| Language | Proposed | Swift |
| License | Proposed | MIT |
| Requirements | Proposed | Apple silicon, macOS 15 or later (same as Estarsel); 16 GB memory recommended for the larger models |
| Name | Ehki (احكي) | Chosen by Obada on 2027-01-01. File names and the project folder still say kalam, the working name |

## Which language

What is hard here: a hold key that is only a modifier, the microphone, putting text into other apps, permissions that survive
updates, and running two models.

| | Good | Bad | Verdict |
| --- | --- | --- | --- |
| **Swift** | Direct access to everything macOS needs. Calls TinyASR through its C header. Small app, no extra runtime. Obada's own language | Mac only. Fewer AI libraries | **Chosen** |
| **Rust** (Tauri) | TinyASR is Rust. Same code could reach Windows | Every Mac feature goes through bridge code; the interface is a web page; two languages to maintain | Right choice if Windows mattered |
| **TypeScript** (Electron) | Fast to build screens, many contributors, official AI SDKs | Ships a whole browser, high idle memory for a menu-bar app, and still needs a native module for keys and text insertion | No |
| **Python** | Best for trying models | Hard to package, slow to start, poor Mac interface. LocalScribe's extra processes come from this | Only for measuring models, never shipped |

Result: the app is Swift. TinyASR (Rust) is compiled once into a static library. llama.cpp (C++) runs as a bundled helper.

## Approaches considered

1. **New Swift app on the same engines (recommended).** Clean structure and our own design. We rebuild the key, recording and insertion.
2. Fork LocalScribe and refactor. Works from day one, but almost every part is replaced: Python helpers, FFmpeg, the single file.
3. Contribute to LocalScribe. Least work, but its owner decides the direction.

## The two choices a person makes

They are independent: any listener works with any output.

| 1. Who listens (on the Mac) | Download | Good for |
| --- | --- | --- |
| QwenCleo | 2.5 GB | Arabic mixed with English; writes English words in English letters by itself; no punctuation |
| TinyASR (default) | none, built into the app (about 95 MB) | Fastest, most accurate on Obada's voice, punctuates; English words come from the word list |

| 2. What gets written | |
| --- | --- |
| As spoken | Arabic stays Arabic, English stays English. Nothing leaves the Mac |
| English | The text goes to the translator the person picked: ChatGPT, Claude, Gemini, or Jais on the Mac, and the model within it (phase 2) |

- Right Option writes as spoken; Right Option + Shift writes English. Both can be changed, and either can be the only one.
- The listener and translator can be switched from the menu bar without opening Settings. Changes apply from the next dictation.
- A new user is not quizzed: setup suggests a listener and as-spoken output, and everything else can wait.
- Jais is not offered as a listener because it cannot hear, nor for cleanup because it changed and answered text in tests.
- Models are entries in one catalogue file (name, size, license, languages, checksum, engine), so adding one that runs on an existing
  engine needs no new screens. Loading any model file a person supplies is a later idea, not phase 1.

## Phase 0: test the engines (before any app code)

Two facts make this necessary:
- Jais depends heavily on the instructions. With plain instructions it left English words in Arabic letters or drifted to formal
  Arabic. With worked examples, four short sentences came out right, in about 1.1 s each. But one dictated question was *answered*
  ("Paris", plus code) instead of being cleaned, and a real dictation still kept نكونتريديوت and برومنت.
- QwenCleo-ASR (1.7B, Apache-2.0) was trained on Egyptian mixed with English and, by its author's numbers, writes English words in
  English letters while listening. That could make cleanup much smaller, or optional.

QwenCleo was run on this Mac (2027-01-01) with the llama.cpp already installed, on its author's own 17.5 s sample:
- 0.9 to 1.3 s per run, about 3 GB of memory, 2.5 GB download (bluewake-labs/QwenCleo-ASR-GGUF, 8-bit, Apache-2.0).
- It wrote presentation, meeting, quiz, convolutional neural networks, CNN and computer vision in English letters. TinyASR took 0.4 s
  and wrote them all in Arabic letters.
- It gives no punctuation and simplified spelling (انا, الكليه), and misheard "مهم قوي" as "مهمه او". TinyASR got those right.
- The sample comes from the model's author, so it proves that it runs, not how good it is on Obada's voice.

Jais was then asked only to punctuate that text. It answered the greeting ("وعليكم السلام"), dropped "وكان عندي meeting", and answered
the question about France again. The safety check must catch all three, and Jais is a weak choice even for punctuation.

Approved by Obada: QwenCleo listens, punctuation comes from a step that can only add marks and fix spelling (to be found in phase 0,
option E below), and TinyASR stays as the small install and for English. Jais moves to offline translation.
It runs in the same llama.cpp helper planned for Jais, so it adds no new runtime.

Tested on seven recordings of Obada's voice (`docs/test-recordings.md`, 1 to 7), kept on disk and out of git.

First look, run 2027-01-01 on recordings 01 to 07 (17 English terms), enough to spot a problem but not to decide:

| | TinyASR | QwenCleo (8-bit) |
|---|---|---|
| Time per clip (4 to 8 s), model loaded | 0.04 to 0.08 s | 0.25 to 0.39 s |
| English terms heard correctly, in any letters | 15 of 17 | 14 of 17 |
| English terms in English letters | 0 of 17 | 10 of 17 (59%) |
| Ordinary Arabic words misheard | none | 2 (نأجل as أجي, فاكهة as فاجها) |
| Punctuation | yes; missed one question mark | none |
| Memory | not measured | about 3.1 GB |

- TinyASR missed Bitrise ("البيت رايس") and refactor ("الفاكتور").
- QwenCleo missed PR ("BR"), refactor ("factor") and file ("الفيل", elephant). "نأجل الـ meeting" became "أجي للميتنج", which changes
  the meaning, and no punctuation step can repair it.
- The vocabulary did not help either one. It made QwenCleo worse: PR became "للبرد" and refactor became "infrastruture".
- Making the recordings louder left QwenCleo's text unchanged, so the quiet microphone is not the cause.
- On these clips QwenCleo misses the 85% pass mark, and TinyASR fails it without a step that writes terms in English letters.

Outcome: both listeners ship and the person picks. TinyASR is the default. Cleanup uses rules only, with no language model: a word
list rewrites known terms from Arabic to English letters (ميرج to merge, بيت رايس to Bitrise). It cannot invent or answer anything.
The risk is a term that is also an ordinary Arabic word, so such words stay out of the built-in list. Vocabulary is not sent to the
listeners, because it did not help either one. TinyASR also runs before QwenCleo on every dictation: it decides whether anyone spoke,
and its text is ready if QwenCleo fails.

## What the person sees

First launch: a short setup window asks for Microphone, then Accessibility, then offers the two listeners with their
sizes. TinyASR is inside the app, so there is something to try at once while QwenCleo downloads. It ends with a text box to try it in.

Speaking: a small pill sits at the bottom of the screen for as long as the microphone is on.

```
( ●  ▂▅▇▃▂  0:07 )      listening
( …  Writing     )      working
( ✓  )                  done, fades
( Copied text is ready   Copy )    could not insert
```

- **Hold Right Option**, speak, release. Double-tap it to keep listening hands-free; press once to stop.
- **Esc** cancels, and is not passed on to the app in front. Pressing any other key while holding cancels too, so Right Option still types special characters.
- A press under 0.3 s does nothing. Hands-free stops at 5 minutes and keeps what was said.
- The key can be changed in Settings.

Menu bar: start/stop, copy last dictation, listener, output (and translator in phase 2), Settings, Quit.
Settings: **General** (key, microphone, launch at login, language Auto/Arabic/English), **Words** (vocabulary), **Models** (download,
size, remove), **About**. Interface in English and Arabic, with right-to-left layout.

## How it works

```
Key -> Recorder -> Chosen listener -> Cleanup rules -> as spoken -----------------> Inserter
                                                             \-> English: chosen translator /   (phase 2)
Translator fails -> the transcript is inserted instead
```

| Part | Does | Notes |
| --- | --- | --- |
| HoldKey | Press, release, double-tap, cancel | Watches modifier changes; needs Accessibility. A Carbon hotkey, as in LocalScribe, is for key combinations |
| Recorder | 16 kHz mono audio in memory | AVAudioEngine; no audio file is written |
| SpeechEngine (protocol) | Audio to transcript | Two in phase 1: TinyASR inside the app, QwenCleo through llama.cpp |
| Cleanup | Transcript to clean text | Pure rules: word list, fillers, spaces. No model, so no safety check is needed until phase 2 |
| Translator (protocol) | Clean text to English | Phase 2 |
| Inserter | Puts text in the target app | See below |
| ModelStore | Download, resume, verify checksum, remove | Pinned versions |
| DictationSession | Runs one dictation from key to text | One state machine; one dictation at a time |

Code layout: a small app target plus one Swift package with a module for each part above, so each is tested without the app.
Swift 6 with strict concurrency; SwiftUI for windows, AppKit for the pill and menu bar.

**QwenCleo**, and later Jais, run in llama.cpp's server as a bundled child process on 127.0.0.1 with a random port and key, not inside the app: a crash cannot take the
dictation with it, and stopping it returns all its memory. It starts loading when the key goes down, and stops after
15 idle minutes. QwenCleo took about 1 s to load here, with the file already cached by macOS; Jais about 5 s, once 14 s. If it is still
loading at release, the pill says so and waits up to 8 s, then TinyASR transcribes the same audio so nothing is lost. Settings can keep it
loaded. It also exits if Ehki crashes.

**What cleanup may change.** It removes fillers (اممم) and a few small words repeated by accident (أنا أنا), fixes spacing around
English words, and applies the word list. It keeps the dialect, the order and every statement, including self-corrections
("الحد، لأ، التلات").

**Inserting text.** The target app and field are remembered when the key goes down.
- Fields that accept it: insert through Accessibility, then read back to confirm.
- Electron apps, browsers, terminals and any field that refuses: paste with Cmd+V. A paste cannot always be confirmed, so the pill
  says "Pasted" and offers Copy for a few seconds instead of claiming success.
- The old clipboard is put back after a short delay, unless something else changed it. Recent macOS versions can ask permission
  before an app reads the clipboard; if so, Ehki skips putting it back instead of adding a permission.
- If the app, window or focused field changed, or it is a password field: do not insert. Show Copy. Never try twice, never press
  Return. Switching chats inside one app without changing the field cannot always be noticed by Ehki; the window is compared, not its title, because titles change on their own (spinners, tab names).

**When things fail**

| Problem | What happens |
| --- | --- |
| No speech | Pill says so; nothing inserted |
| QwenCleo missing, crashed or out of memory | TinyASR takes over for that dictation and the pill says so |
| Could not insert | Text kept, Copy on the pill and in the menu |
| Microphone unplugged | What was recorded so far is transcribed |
| Another app has turned on secure keyboard input | Ehki may not see keys; the pill says so, and the menu can still stop or cancel |
| Permission missing | Pill opens the right Settings page |
| Download interrupted or corrupted | Resumes; a bad file is never loaded |

**Privacy.** Phase 1 uses the network only to download models. No analytics. Audio stays in memory and is dropped after the
transcript. The last text is kept in memory until the next one or Quit.

**Vocabulary in phase 1.** Each entry: the word, and what it gets heard as. A built-in list covers common developer terms and can be
switched off; the person's own words win over it. Prefixes are kept: للميرج becomes "للـ merge", والبيلد becomes "والـ build".
Stored as one readable file. Notes and "when it fits" arrive with the translator in phase 2.

## Shipping

GitHub Releases with a signed, notarized app using Obada's personal Developer ID, which keeps permissions across updates. Not the App
Store: its sandbox does not allow inserting text into other apps this way. Development builds use one fixed certificate for the same
reason. Never the company certificate. Publishing the repo and the first release each wait for Obada's go-ahead.

## Testing

- Automatic: key state machine, cleanup, vocabulary, insertion decisions, model download. Speech and cleanup on the seven
  recordings, run on Obada's Mac because they are private.
- By hand before each release: TextEdit, Notes, Safari, Chrome, Slack, T3 Code, Xcode, Terminal; a password field; switching apps
  while it works; unplugging the microphone.

Phase 1 is done when the manual list passes and Obada has used it instead of Wispr Flow for two working days.

## After phase 1

| Estarsel feature | Phase |
| --- | --- |
| Hold to speak, double-tap, pill | 1 |
| As spoken, English words in English letters, cleanup | 1 |
| Vocabulary with "heard as", note, "always" | 1 |
| Vocabulary "when it fits" | Hints in 1, full use of the note in 2 |
| Choice of listener (not in Estarsel) | 1 |
| Choice of translator and its model (not in Estarsel) | 2 |
| English output | 2 |
| History (encrypted), fix a misheard word from it | 3 |
| Other dialects | 3, measured first; the engines may already manage |
| Vocabulary on two computers | Export and import in 3; no sync server |
| Windows, accounts, billing | No |

### Phase 2: translation with your own account

Settings gets a **Translate** page. Each service is off until the person turns it on, and can use a subscription or an API key.

```
Translate to English   [ on ]      Shortcut: Right Option + Shift
Using  ( ChatGPT v )   Model  ( cheaper … better v )

ChatGPT   Signed in            [ on  ]
Claude    Uses your Claude Code [ off ]
Gemini    API key or Antigravity [ off ]
Jais      On this Mac, free    [ on  ]
```

| Service | Subscription | Model list |
| --- | --- | --- |
| ChatGPT | OpenAI's sign-in for open-source apps, then direct requests. `codex exec` took 6.8 s and 11k tokens for one sentence | From OpenAI, for that account |
| Claude | Runs the person's own unmodified `claude`, already signed in. 1.6 s with Haiku | Claude Code's model names, plus a custom one |
| Gemini | Runs the person's own `agy`, already signed in. Not measured yet | From `agy models` |
| Any | API key in Keychain | From the service |

Rules: Ehki never shows a Claude or Google sign-in of its own and never reads their saved logins. Tools are switched off in those
runs. Only text is sent, and the pill shows which service is working. If it fails, the Arabic text is inserted and the pill says so.

Known risk, shown before turning these on: Anthropic's rules do not clearly cover this use, and a Google forum reply says using a
personal plan through another app is not allowed and can suspend the account. An API key avoids both. Check both again before phase 2.

## Calls made while writing, for Obada to check

- Self-corrections are kept, not resolved.
- QwenCleo stays in memory (about 3 GB) for 15 minutes after use.
- Windows, syncing and live text are out.

## Left to the builder

Exact visuals of the pill and windows within the sketches above, module names, the download library, timings of animations.
