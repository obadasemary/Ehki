# Phone trial results

2 January 2027, on an iPhone 15 Pro Max and an iPad Pro 11 (M4), both on 27.2.1. TinyASR Arabic, without live text. Memory is in MiB.

**Clip** means a synthetic voice fed to the listener inside the keyboard, with the web page loaded and the microphone off. **Live** means a real voice, started by a person.

## Answers

| Question | iPhone | iPad | Answer |
|---|---|---|---|
| Does TinyASR fit in the keyboard? (at least 30 free, no closures) | Clip: 65 free. Live: 49 free | Clip: 160 free. Live: 201 free | iPad: Go. iPhone: passes after one closure in the first build, and 60 seconds of live speech is untested |
| Does recording start in Notes, Messages, Safari and a chat app? (49 of 50) | 52 of 52, and 52 of 52 in the first build | 52 of 52 | Go |
| Done to text (under 2 s) | Live: 0.6 to 1.6 s for 8 to 43 s of speech. Clip of 10 s: 0.28 s | Live: about 0.15 s. Clip of 10 s: 0.12 s | Go |
| App session: 5 minutes in the background, then listen (10 of 10) | 1 of 1, after 309 s | 1 of 1, after 314 s | Works, but 2 tries are not the 10 the plan asks for |
| Apple's listener in Arabic | Runs in the keyboard, peak 12 | Runs in the keyboard, peak 15 | It fits. Quality unknown |

## Memory in the keyboard

| | iPhone | iPad |
|---|---|---|
| Limit | 177 | 290 |
| Keyboard alone | 6 | 6 |
| With the web page | 11 | 11 |
| TinyASR loaded | 61 | 61 |
| Peak, clip run with 60 s speech without pauses | 112 | 130 |
| Peak, live | 128 (up to 43 s of speech) | 89 (up to 13 s of speech) |

The peaks are the system's own highest value for the process. The trial's 10 ms samples in the raw report are lower, because they miss short spikes.

On the iPhone, resting memory rose from 60 to 81 when the keyboard opened in the third app, and stayed there. The cause is unknown, and it takes 21 from the live margin.

Each clip run was 20 dictations, 5 of them 60 seconds long, at 8 times normal speed, then 3 at normal speed.

## One closure, caused by the trial

In the first build the iPhone keyboard closed once during live speech, with about 3 MB free. Each time the keyboard opened again it loaded a second TinyASR and kept the first. With one shared TinyASR, which is freed when it is no longer needed, it did not happen again in 4 live dictations across 4 apps. No system report naming the closure was found, so memory is the likely cause, not a proven one. **The real keyboard must keep one listener for the whole process.**

## Apple's listener

- iOS lists one Arabic, Saudi Arabia, and only through `DictationTranscriber`. `SpeechTranscriber` lists none.
- The app and the keyboard count as different owners. The keyboard has to reserve the language itself, even when the app already has it.
- From Done to text: 0.06 to 0.08 s after 10 s of speech and 0.4 to 1.1 s after 60 s.

## Other findings

- A wildcard development profile and a shared keychain group were enough. No app identifier, app group or other Apple account item was created.
- `UITextInputMode` lets the app's own text field open the Ehki keyboard by its language code, which makes repeat tests possible without touching the keyboard list.
- On the iPad the keyboard was missing in Safari and the chat app at first and worked later. Reopening those apps was suggested; the cause was not checked.
- In the app, TinyASR's memory grows with the length of speech: 217 after 60 seconds on the iPhone.

## Not tested

- Any live dictation of 60 seconds in the keyboard; the longest was 43 seconds.
- Ten background sessions, a phone call during one, or a session with the screen locked.
- Apple's listener with a live voice, and its quality in Egyptian Arabic.
- TinyASR quality by Ehki's own check. Background noise was not tested.
- Older or smaller devices, Lockdown Mode, Bluetooth microphones, and the floating iPad keyboard.
- A start counts when the first piece of audio arrives, even if it is silent. The live dictations in all four apps are the proof of real sound.
- The 13 starts in each app ran one after another in one opening of the keyboard, so they say less about a first start of the day.
