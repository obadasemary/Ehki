# Meeting capture on macOS: research findings

Date 2027-01-01. For Ehki: Swift 6, macOS 15+, Apple silicon, Developer ID, notarized, hardened runtime, no sandbox.

**How this was made.** Desk research only. Nothing was recorded, built, run or installed.

- Public web pages, public GitHub code, and local SDK headers from Xcode 26.3.
- Three Ehki files were read to compare against the findings: `Sources/Ehki/MicrophoneRecorder.swift`, `Resources/Info.plist`, and the entitlements file.
- macOS 27 is current, but its SDK was not available here. macOS 27 statements come from the web.

**Labels**

- No label: read at the source (Apple doc, SDK header, or the project's own code or docs). A project's measurement is that project's, on its hardware.
- **UNCONFIRMED**: secondary, conflicting, or not tested.
- **SNIPPET ONLY**: an Apple forum thread seen only as search-result text. The forum blocked direct reading.

Header paths are relative to `/Applications/Xcode 26.3.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/System/Library/Frameworks/`.

---

## 0. Recommendation

### Design

| Part | Choice | Why |
|---|---|---|
| Other side | One **global Core Audio process tap**, mono, excluding Ehki | Audio-only permission. Covers Zoom, Teams, Slack, Chrome, Safari and FaceTime without helper-process lookup |
| Container | Private aggregate device holding **only the tap**, tap listed at creation, auto-start off, drift compensation on | Matches Chromium. Avoids two reported failures (section 1.5) |
| User's side | **Separate mic stream. Which API is an open fork, see below** | Keeps "me" and "them" apart with no speaker model |
| Alignment | Both streams anchored in host time, then advanced by sample count with small drift corrections. Gaps filled with silence. Each resampled to 16 kHz mono, **two files** | An aggregate of mic plus tap is not needed |
| Recovery | Rebuild tap and aggregate on device, rate or `coreaudiod` change, on a stall, and on suspicious zeros | Silent failure is the main risk of this API |
| Detection | Which process has the mic open, plus power assertions. **Ask, never auto-record** | No permission needed |
| ScreenCaptureKit | Not used | Needs screen permission, asks again over time, cannot hear FaceTime |

### The open fork: the mic

Ehki's current recorder may not work during a call. Two independent sources report that when a call app turns on Apple's voice processing, the **built-in mic becomes three very quiet channels for every other app**.

- Biscotti measured `AVCaptureSession`, Ehki's API, at a peak of about 0.004 (about -48 dBFS) during a call. Levels were fine with no call. Applies to FaceTime and browser calls. [notes](https://github.com/scosman/Biscotti/blob/main/specs/research/audio/mic_capture_level_findings.md)
- A Mozilla engineer reproduced it on an M3: with voice processing in one app, the built-in mic "gets 3 very quiet channels exposed to *all apps*". [bug 1896938, comment 22](https://bugzilla.mozilla.org/show_bug.cgi?id=1896938#c22). The bug is still REOPENED, last changed 2026-12-15.

Ehki asks for one channel and fails only when no buffer arrives within 3 s (`MicrophoneRecorder.swift` lines 42-48, 77-85). It would save a near-silent track with no error.

Whether this happens on current macOS, on the target Mac, with Zoom, Teams and Meet, is **UNCONFIRMED**. One live test decides:

| Option | For | Against |
|---|---|---|
| A. Plain mic + digital gain | Simplest. Does not touch the call | Amplifies noise. Biscotti suggests +20 to 30 dB as a fallback. Arabic accuracy at that level unknown |
| B. Voice-processing mic (`AVAudioEngine`) | Biscotti: peak about 0.54 against 0.004. Echo reduction included. Its processing cannot be bypassed: Mozilla found the mic stays very quiet in bypass (comment 22) | Makes the call quieter: Anarlog measured **8 dB** at Apple's lowest setting. Fragile setup (section 4.1) |
| C. Plain HAL input callback | Full control of device and channels. pasrom moved to it after engine hangs | Likely gets the same quiet channels. **UNCONFIRMED** |

**The quiet-mic problem depends on the mic, not on speakers or headphones.** Both reports concern the built-in mic. Other mics are probably unaffected, **UNCONFIRMED**.

### Mic and echo together

Test option A first. "A works" means speech is usable after gain.

| Mic | Output | If A works | If A fails |
|---|---|---|---|
| Built-in | Speakers | Plain mic + gain. After the call, cancel echo against the tap track, check it, fall back to removing duplicate text | Voice processing. Keep duplicate-text removal as a backstop |
| Built-in | Headphones | Plain mic + gain. No echo handling | **No good answer yet.** Suggest using the headset's own mic. Voice processing is the last resort: it lowers the call by up to 8 dB (measured on speakers), and pasrom saw `AVAudioEngine` switch the headset to call mode 4 of 4 times |
| Headset or external | Headphones | Plain mic. No echo handling | Same, as the problem is not expected here |
| External | Speakers | Plain mic, then echo handling as in the first row | Same, as the problem is not expected here |

The second row matters most. Headphones with the built-in mic is a common setup, and Granola recommends the built-in mic.

Keep the raw mic track until the transcript is accepted. Recommend headphones in the interface, and do not recommend a mic until test 1 is done.

---

## 1. Core Audio process taps

### 1.1 What the API offers

- `AudioHardwareCreateProcessTap` and `AudioHardwareDestroyProcessTap`, **macOS 14.2+**. These are the only two functions in the header, and neither concerns permission. `CoreAudio.framework/Headers/AudioHardwareTapping.h:42-54`
- Scope, in `CoreAudio.framework/Headers/CATapDescription.h`:
  - Listed processes, stereo (L56) or mono (L74).
  - Everything **except** listed processes, stereo (L66) or mono (L83). Pass Ehki's own process object here.
  - One device and stream (L97, L111).
- Mute behaviour (L30-34, L173): unmuted is the default, so audio is captured and still heard. Ehki needs the default.
- **macOS 26+ only**: `bundleIDs` (L135), and `processRestoreEnabled` (L166), which reattaches a tapped app after it restarts. Not usable on a macOS 15 minimum without a fallback.
- An existing tap's description can be changed in place. `AudioHardware.h:2011-2027`
- Apple's guide: [Capturing system audio with Core Audio taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps)
- Taps capture before output volume and mute, so a muted Mac still records the other side. [Tasevski](https://darkotasevski.dev/writing/capturing-macos-system-audio-with-a-core-audio-process-tap/), measured on macOS 26.

### 1.2 Global or per app

**Global is recommended.** Per-app capture needs special cases:

- **Chrome, Edge, Brave**: one audio process plays all tabs. **A tap cannot isolate one tab**, only the whole browser. [pasrom ChromiumHelperFilter.swift L9-47](https://github.com/pasrom/meeting-transcriber/blob/main/tools/audiotap/Sources/ChromiumHelperFilter.swift)
- **Safari**: sound comes from `com.apple.WebKit.GPU`, outside Safari.app. Linking it to Safari needs a private function. pasrom once recorded an hour of silence by tapping Safari's own process. [ProcessResponsibility.swift](https://github.com/pasrom/meeting-transcriber/blob/main/tools/audiotap/Sources/ProcessResponsibility.swift)
- **macOS 27**: parent-process matching for WebKit reportedly fails, which one app showed as a false "permission denied". The cause was inferred from code. [kaset #502](https://github.com/sozercan/kaset/issues/502), **UNCONFIRMED**
- **FaceTime and iPhone calls**: played by a system daemon, `com.apple.avconferenced`.

Cost of global: it also hears music, alerts, VoiceOver and other tabs. Say so in the interface. A later "only this app" option can follow [Chromium's helper selection](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/media/audio/mac/catap_audio_input_stream.mm) (L395-411, L1238-1267).

### 1.3 Permission

- Info.plist needs `NSAudioCaptureUsageDescription`, [macOS 14.2+](https://developer.apple.com/documentation/bundleresources/information-property-list/nsaudiocaptureusagedescription).
- Hardened runtime needs `com.apple.security.device.audio-input`. Ehki has it. Source: Minutes and Biscotti notes, not an Apple statement about taps.
- Settings: **System Settings > Privacy & Security > Screen & System Audio Recording**. Apple: "You can allow apps to record both your screen and audio, or just your audio." [Apple Support](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac). The audio-only list is titled "System Audio Recording Only" in third-party guides.
- Indicator: a **purple dot** means "the system audio is being recorded". Orange is the mic. Only one dot shows at a time. [Apple Support](https://support.apple.com/guide/mac-help/quickly-change-settings-mchl50f94f8f/mac)

**What triggers the prompt: sources conflict.** Apple says the first start of recording from an aggregate that contains a tap. Chromium (L827-848) and Tasevski see it at IO callback creation. Biscotti's notes say tap creation. Treat the whole sequence as possibly blocking.

**It blocks.**
- Tasevski measured 1.3 to 11 s inside the IO-callback call. Never do this on the main thread.
- Chromium: if the prompt is unanswered for **60 s**, the call times out and **every later Core Audio call in that process fails until it restarts** (L827-848, bug 480007015). That would also break dictation. Ask during setup, not when a meeting starts, and offer "Restart Ehki" on timeout.

**Denied means silence, not an error.** Calls succeed and buffers hold exact zeros. Measured by Tasevski on macOS 26. Same in [forum 863750](https://developer.apple.com/forums/thread/863750) (**SNIPPET ONLY**).

**Checking permission**
- No documented public call exists to check **or to request** it. Starting a tap is the request. [AudioCap](https://github.com/insidegui/AudioCap) uses a private framework. Tasevski found that answer stale until relaunch.
- **Chromium has a check built from public calls.** After creating the IO callback, it reads `kAudioTapPropertyDescription` and writes the same value back. An error means permission is missing (L858-865, L1337-1361). It has shipped by default since 2025-05, and the flag was removed in 2026-12 as permanent. The behaviour is undocumented by Apple, so **UNCONFIRMED** for Ehki.
- Backup: zeros for a while **while another process is playing** suggests denial. [Sonpiaz](https://sonpiaz.com/writing/allowed-because-nothing-failed) uses 45 s and clears on the first non-zero sample.

**Monthly re-approval**
- It applies to screen capture, started in macOS 15, and was eased in 15.1. [9to5Mac](https://9to5mac.com/2024/08/14/macos-sequoia-screen-recording-prompt-monthly/), [MacRumors](https://www.macrumors.com/2024/10/07/apple-screen-recording-popup-update/)
- Two apps and Biscotti's notes say audio-only taps are exempt: [Parrot](https://github.com/turantekin/parrot/blob/main/Parrot/Services/PermissionFlow.swift) ("measured") and [SnapClip](https://github.com/Mahid970/SnapClip). **Apple does not say so. UNCONFIRMED.**
- Against it: [matchboxplugins](https://www.matchboxplugins.com/stream-ab/support) says the macOS 26 **audio** prompt can use the same "bypass the system private window picker" words as the repeating one.

**Development** (all secondary, **UNCONFIRMED**)
- Test from the signed .app. An unbundled binary may not get the prompt. [Nowsee](https://github.com/Sergio-prog/Nowsee/blob/main/docs/ENGINEERING.md), [aitchdien](https://www.aitchdien.com/posts/capturing-system-audio-macos-core-audio-vs-screencapturekit)
- Permission follows the signature, so ad-hoc rebuilds may lose it.
- Reset with `tccutil reset AudioCapture <bundle-id>`.

### 1.4 Aggregate device

- Make it private, so it is not saved and other apps do not see it. `AudioHardware.h:1605-1614`
- **Auto-start off.** When on, start waits for the first tapped sound (L1635-1645). Muesli traced a **Zoom join hang** to it on macOS 26.6.2. [PR 605](https://github.com/Muesli-HQ/muesli/pull/605)
- **List the tap when creating the aggregate.** Adding it afterwards gave zeros on macOS 26. [AudioTee PR 14](https://github.com/makeusabrew/audiotee/pull/14)
- **Conflict: include the output device?** Tap-only: Chromium, Anarlog, Meetily, Minutes. With output device: pasrom and [Nowsee](https://github.com/Sergio-prog/Nowsee/blob/main/docs/ENGINEERING.md), the latter saying tap-only gives silence. Start tap-only, because Chromium ships it at scale and it does not depend on one output device.
- **Conflict: callbacks while nothing plays.** Tasevski saw continuous zeros with auto-start off. Others saw no callbacks. Handle both.
- **Read the format, never assume it.** Tasevski's tap said 48 kHz while IO ran at 44.1 kHz. Biscotti's global tap delivered **6 channels**.

### 1.5 Known failures

| Failure | Source | Response |
|---|---|---|
| Tap turns to all zeros mid-session, minutes to 16 min in, while sound is audible | [Forum 825780](https://developer.apple.com/forums/thread/825780), macOS 26.5 beta, **SNIPPET ONLY** | If zeros while another process plays, destroy and rebuild tap and aggregate |
| Rate changes when a Bluetooth headset mic opens. Other side became 3x fast in a third of one file | [Minutes investigation](https://github.com/silverstein/minutes/blob/main/docs/investigations/bluetooth-tap-sample-rate-2026-10-19.md) | Use the aggregate's live input format, listen for changes, rebuild |
| Start blocks when two apps tap the same device | [Forum 848578](https://developer.apple.com/forums/thread/848578), macOS 27.0, **SNIPPET ONLY** | Deadline on every start and stop |
| macOS 14 does not handle rate mismatch | Chromium L139-146, fixed in 15 | None, minimum is 15 |
| `coreaudiod` restarts | `kAudioHardwarePropertyServiceRestarted`, `AudioHardware.h:631` | Rebuild everything |
| Teardown hangs if the device vanished | [Nowsee](https://github.com/Sergio-prog/Nowsee/blob/main/docs/ENGINEERING.md), **UNCONFIRMED** | Off main thread, with a deadline |

---

## 2. ScreenCaptureKit audio

- `capturesAudio` and `excludesCurrentProcessAudio`, macOS 13. `captureMicrophone`, macOS 15. `ScreenCaptureKit.framework/Headers/SCStream.h` L295, L310, L360
- Mic buffers arrive in the mic's own format, separate from system audio (L26).
- Permission is the **screen** one. Public check and request exist: `CoreGraphics.framework/Headers/CGWindow.h:294-298`

| | Process tap | ScreenCaptureKit |
|---|---|---|
| The person is asked for | System audio | Screen and system audio |
| Asked again | Not expected, UNCONFIRMED | Yes, still seen on [macOS 26.2](https://vistaar.studio/guides/screen-recording-permission-mac/) |
| Public permission check | No | Yes |
| FaceTime and phone calls | Yes | Silence, per [Minutes](https://github.com/silverstein/minutes/blob/main/docs/plans/2026-10-28-core-audio-tap-call-capture.md) |
| Side effects | Purple dot | "Currently Sharing" state that **hid all notification banners** (Tasevski) |
| macOS 27 | Two-app start block (section 1.5) | Request call shows nothing on 27.3 beta 2, [forum 858698](https://developer.apple.com/forums/thread/858698), **SNIPPET ONLY** |

Verdict: do not build it now. Meetily still defaults to it, so it works as a later fallback if taps fail on some Mac.

---

## 3. Mic and system audio together

### 3.1 Alignment

Use **separate streams on one clock**, not one aggregate with both. The two devices have separate clocks and drift apart over an hour, so counting samples alone is not enough.

**Method:** anchor each track at its first buffer's capture time, advance by sample count, and correct drift in small steps. The aim is **no sudden lag jumps mid-call**.

- pasrom's live captions once followed every timestamp. The lag moved mid-call and cancellation fell to about 0 dB. Its timestamps were taken after the file write, so they included queue delay. HAL and `CMSampleBuffer` times are capture times and should be steadier.
- In its synthetic test, a +16 ms lag step cost about 18 dB. [echo.md](https://github.com/pasrom/meeting-transcriber/blob/main/docs/architecture/echo.md)

What others do:

- [Anarlog meeting-capture](https://github.com/fastrepl/anarlog/tree/main/tools/meeting-capture) puts both on the host clock at 48 kHz and writes gaps as silence. pasrom does the same and notes that no aggregate is needed.
- Minutes corrects tap drift at 50 ms and rebuilds if the measured rate is more than 15 % off.
- **`AVCaptureSession` can do this.** Buffer times are on `synchronizationClock`, and the header shows converting with `CMSyncConvertTime` (`AVFoundation.framework/Headers/AVCaptureSession.h:622-638`). Convert to `CMClockGetHostTimeClock()`, which uses `mach_absolute_time` (`CoreMedia.framework/Headers/CMSync.h:124-131`), the tap callback's timebase.
- Ehki **discards buffer times today** (`MicrophoneRecorder.swift:93-105`) and holds all samples in memory. A meeting needs times and writing to disk as it goes.
- Every reference app checked for alignment uses the HAL or `AVAudioEngine` mic. Alignment through `AVCaptureSession` is supported by the header but **UNCONFIRMED** in practice.

### 3.2 Bluetooth

- Opening a headset's mic moves it from music mode to call mode, lowering quality both ways. Minutes saw AirPods output fall from 48 to 24 kHz. Chromium handles the same change (L1062-1077).
- **Open the mic first**, wait for the route to settle, then build the tap. On a simulated headset pasrom had 30 of 30 silent starts without the wait and 0 of 30 with it. [recording.md](https://github.com/pasrom/meeting-transcriber/blob/main/docs/architecture/recording.md)
- Recording from the Mac's **built-in mic** can leave the headset in music mode, and [Granola](https://docs.granola.ai/help-center/troubleshooting/transcription-issues) recommends it. If the call app itself uses the headset mic, the headset is in call mode anyway.
- pasrom found `AVAudioEngine` with a pinned built-in mic still switched the headset, 4 of 4. That counts against option B with headphones.

### 3.3 Mic shared with the call app

- macOS normally lets several apps read one mic. The exception is exclusive access, `kAudioDevicePropertyHogMode` (`AudioHardware.h:932`).
- Sharing works but level may not. See the fork in section 0.
- A developer recording alongside Zoom reports that voice processing in one app can cut the other's input. [Forum 751100](https://developer.apple.com/forums/thread/751100), **SNIPPET ONLY**. So option B could also affect the **call itself**. Test from the far end.
- **Muting in Zoom does not mute Ehki.** Ehki would still record what the person says while muted. This is inferred from separate streams. It needs a visible warning or a pause button.

### 3.4 Sleep, lid and App Nap

- Hold `ProcessInfo.beginActivity` with user-initiated and latency-critical options. The header names audio recording as the intended use. `Foundation.framework/Headers/NSProcessInfo.h:99, 136, 155`
- The header says an activity turns off some or all of the system's battery-saving heuristics (L91). Whether App Nap would slow an app with active audio is **UNCONFIRMED**. Holding the activity is cheap protection.
- This stops idle sleep. The **display may still sleep**, which is fine for audio.
- **It does not stop lid-close sleep**: "The system may still sleep for lid close, Apple menu, low battery". `IOKit.framework/Headers/pwr_mgt/IOPMLib.h:285-287`. Save continuously, close the segment on sleep, mark the gap, and rebuild on wake.
- Tap behaviour across display sleep: no source found. **UNCONFIRMED**.

---

## 4. Echo

On speakers, the mic hears the other side, so their words also appear as the user's. pasrom found clear bleed in 34, 60 and 77 % of windows in affected recordings, and 0 % in clean ones. [echo.md](https://github.com/pasrom/meeting-transcriber/blob/main/docs/architecture/echo.md)

### 4.1 Apple voice processing

- `setVoiceProcessingEnabled` on the input node. Engine must be stopped. `AVFAudio.framework/Headers/AVAudioIONode.h:132-155`. Automatic gain is on by default (L219).
- Ducking levels are Default, Min, Mid and Max. **There is no off** (L66-71).
- Anarlog measured the call **8 dB quieter** at minimum on built-in speakers. [README](https://github.com/fastrepl/anarlog/blob/main/tools/meeting-capture/README.md)
- Setup traps from Biscotti's hardware runs (macOS 15):
  - Input becomes 9 channels. Take channel 0 by hand.
  - Input and output rates must match, or start fails with -10875.
  - With nothing playing to the output, the mic stutters. They play silence and force the output device to 48 kHz, with a short glitch at start and stop.
- It follows the system Mic Mode. Biscotti heard Voice Isolation reduce speaker bleed. An app can read the mode (`AVCaptureDevice.h:2569-2597`), but the person chooses it.

### 4.2 Our own canceller with the tap as reference

**Conflict:** Biscotti calls this impractical live, because the tap arrives after the echo. Anarlog does it live by buffering and aligning up to 600 ms (`crates/audio-actual/src/capture/stream.rs:30-41`). Either way, **after the call the objection disappears**, since both tracks are complete. Ehki should run it then.

| Option | Licence | Notes |
|---|---|---|
| [LocalVQE](https://github.com/localai-org/LocalVQE) | Apache-2.0 | 16 kHz, C++ on ggml. `v1.4-AEC` removes **only echo**, 203 K parameters, about 3 MB. Used by pasrom (off by default) and Muesli |
| [dtln-aec-coreml](https://github.com/MimicScribe/dtln-aec-coreml) | MIT | Core ML, so Mac-native. Original [DTLN-aec](https://github.com/breizhn/DTLN-aec) is MIT. Muesli's fallback |
| [speexdsp](https://github.com/xiph/speexdsp/blob/master/COPYING) | BSD-style | Small C code. [Purr](https://github.com/iamarunbrahma/purr/blob/main/Sources/Purr/EchoCanceller.swift) runs it after recording: 10 ms frames, 300 ms tail, 16 kHz |
| WebRTC AEC3 | BSD-3 | [C++ package](https://github.com/tonarino/webrtc-audio-processing), [Rust port](https://github.com/dignifiedquire/sonora). Heaviest to build |

**First candidate: LocalVQE `v1.4-AEC`.** It leaves the voice and room unchanged, which should suit speech recognition better than models that also remove noise. Its published scores come from the ICASSP 2022 test set, not Arabic. Ehki already ships ggml through llama.cpp, so check for symbol clashes. Baseline to beat: speexdsp, as in Purr.

Rules seen in working apps:
- Check the result. pasrom found that on some recordings LocalVQE removes nothing.
- Do not combine cancellation with an energy gate. The gate deletes the user when both speak.
- Align before cancelling, and keep the lag steady (section 3.1).
- Expect modest results on real speakers. With steady alignment, pasrom's live run held **11 to 15 dB** on laptop speakers, and no echo line was captioned. [echo.md](https://github.com/pasrom/meeting-transcriber/blob/main/docs/architecture/echo.md)

### 4.3 Removing duplicates in text

- pasrom compares loudness shapes in 10 s windows (correlation above 0.7, lag -200 to +300 ms), then drops mic lines that repeat the other side.
- Good as a backstop. Weak when both talk at once, and it relies on two transcripts agreeing, which is less sure for mixed Arabic and English.

### 4.4 What others do

| App | Capture | Echo |
|---|---|---|
| Anarlog (was Hyprnote/Char) | Tap + separate mic | Voice processing on speakers, plain on headphones ([README](https://github.com/fastrepl/anarlog/blob/main/tools/meeting-capture/README.md)). Also a DTLN canceller ([crates/aec](https://github.com/fastrepl/anarlog/tree/main/crates/aec), [echo.rs](https://github.com/fastrepl/anarlog/blob/main/crates/audio-actual/src/native_meeting/echo.rs)) |
| pasrom | Tap + HAL mic | Bleed detection, text de-dup, optional LocalVQE ([EchoRemedy.swift](https://github.com/pasrom/meeting-transcriber/blob/main/app/MeetingTranscriber/Sources/Audio/EchoRemedy.swift)) |
| Muesli | Tap | LocalVQE, then DTLN ([MeetingNeuralAec.swift](https://github.com/Muesli-HQ/muesli/blob/main/native/MuesliNative/Sources/MuesliNativeApp/MeetingNeuralAec.swift)) |
| Purr | System audio + mic | speexdsp after recording ([EchoCanceller.swift](https://github.com/iamarunbrahma/purr/blob/main/Sources/Purr/EchoCanceller.swift)) |
| Meetily | ScreenCaptureKit default, tap optional ([backend_config.rs](https://github.com/Zackriya-Solutions/meetily/blob/main/frontend/src-tauri/src/audio/capture/backend_config.rs), [core_audio.rs](https://github.com/Zackriya-Solutions/meetily/blob/main/frontend/src-tauri/src/audio/capture/core_audio.rs)) | None found in a limited search, **UNCONFIRMED** |
| Granola (closed) | Mic + system audio | Says it filters echo, method not given. [Docs](https://docs.granola.ai/help-center/troubleshooting/transcription-issues) |
| Recall (closed) | Desktop SDK | Claims built-in cancellation in [its own blog](https://www.recall.ai/blog/how-to-access-to-system-audio). No method given |

---

## 5. Detecting a meeting

No mic use and no permission needed:

1. **Cheap wake-up**: `kAudioDevicePropertyDeviceIsRunningSomewhere` on input devices (`AudioHardware.h:918-920`). Says a mic is on, not who uses it.
2. **Who**: `kAudioProcessPropertyIsRunningInput` and `IsRunningOutput`, with process ID and bundle ID (L1953-1983). pasrom states no extra entitlement is needed.
3. **Extra evidence**: power assertions through `IOPMCopyAssertionsByProcess`. Chromium browsers hold "WebRTC has active PeerConnections", Teams "call in progress", and Zoom and Webex have their own. [PowerAssertionDetector.swift](https://github.com/pasrom/meeting-transcriber/blob/main/app/MeetingTranscriber/Sources/Detection/PowerAssertionDetector.swift). No such signal is known for Safari.

**Best rule found**, from [OpenOats ADR 0005](https://github.com/yazinsai/OpenOats/blob/main/docs/adr/0005-meeting-detection-asks-about-the-app-on-the-mic.md):
- A known call app holds the mic for **5 s** and also plays audio, or a camera is on.
- The call ends after the app leaves the mic alone for **20 s**.
- Prompt once per call. Never start by itself.
- Their earlier rule, "a mic is on and a meeting app is open", gave 11 false recordings in 45 minutes.

Exclude Ehki, whose dictation also opens the mic. Apps that release the mic on mute may look like the call ended, so **offer** to stop and do not stop silently.

Bundle IDs (match by prefix, confirm on a real Mac): `us.zoom.xos`, `com.microsoft.teams2` including its `.modulehost` helper, `com.tinyspeck.slackmacgap`, `com.google.Chrome`, `com.apple.Safari` through `com.apple.WebKit.GPU`, `com.apple.avconferenced`. The Zoom and Slack IDs match OpenOats' `CallDetector.swift`.

Meeting names from window titles need Screen Recording. Use the calendar instead.

### Calendar (optional)

- EventKit reads accounts already added to macOS Calendar. Source types include Exchange, CalDAV and subscribed (`EventKit.framework/Headers/EKTypes.h:176-183`). Google should arrive as CalDAV, **UNCONFIRMED**. No Google sign-in needed in Ehki.
- Needs `NSCalendarsFullAccessUsageDescription` and [`requestFullAccessToEvents`](https://developer.apple.com/documentation/eventkit/ekeventstore/requestfullaccesstoevents(completion:)), macOS 14+.
- **There is no read-only option.** [Apple](https://developer.apple.com/documentation/eventkit/accessing-the-event-store): "To read events or reminders from the event store, your app needs full access." The prompt sounds stronger than the use, so ask only when the person turns the feature on.
- Hardened runtime also needs `com.apple.security.personal-information.calendars`. Apple lists it under [Hardened Runtime](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.personal-information.calendars), and Biscotti was refused without it on macOS 15.

---

## 6. Reference code and licences

Licences read on 2027-01-01 through `gh api repos/OWNER/REPO/license` unless noted. Keep the original notice with any copied code.

**Usable in an MIT app**

| Repo | Licence | Use it for |
|---|---|---|
| [fastrepl/anarlog](https://github.com/fastrepl/anarlog) | MIT | `tools/meeting-capture`: Swift, macOS 15+. Closest match. Alignment, rebuilds, headphone detection. Its tap sets auto-start **on** (`CallAudio.swift:378`), so do not copy that |
| [pasrom/meeting-transcriber](https://github.com/pasrom/meeting-transcriber) | MIT | Best written evidence on failures, Bluetooth, bleed and detection |
| [Chromium](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/media/audio/mac/catap_audio_input_stream.mm) | BSD-3 | Permission check, aggregate settings |
| [insidegui/AudioCap](https://github.com/insidegui/AudioCap) | BSD-2 | Smallest Swift tap example. Skip its private permission code |
| [yazinsai/OpenOats](https://github.com/yazinsai/OpenOats) | MIT | Call detection |
| [Muesli-HQ/muesli](https://github.com/Muesli-HQ/muesli) | MIT | Echo cancelling with delay estimate |
| [iamarunbrahma/purr](https://github.com/iamarunbrahma/purr) | MIT | speexdsp in Swift |
| [silverstein/minutes](https://github.com/silverstein/minutes) | MIT | Rate handling and call capture |
| [Meetily](https://github.com/Zackriya-Solutions/meetily), [RecapAI/Recap](https://github.com/RecapAI/Recap), [tobi/recorder](https://github.com/tobi/recorder), [quill](https://github.com/humanitas-labs/quill) | MIT | Not reviewed in depth |
| [mozilla/cubeb](https://github.com/mozilla/cubeb) | ISC | Voice-processing edge cases |

Anarlog says code that began under GPL was approved for MIT on 2026-11-19. Record the commit you copy from. Commit seen: `08cec8bec3`.

**Check first**
- [makeusabrew/audiotee](https://github.com/makeusabrew/audiotee): README says MIT, but there is no LICENSE file and the API returns 404.
- `pasrom/localvqe-xcframework`: licence not recognised by GitHub. Build LocalVQE from upstream.

**Do not copy code**
- `scosman/Biscotti`: PolyForm Perimeter 1.0.1. Used here only as evidence.
- `turantekin/parrot`, `saurabhav88/EnviousWispr`: GPL-3.0.

---

## 7. Practical limits

- **FaceTime and iPhone calls**: a global tap hears them and ScreenCaptureKit does not. pasrom measured phone calls on macOS 27.3. Capture was reportedly broken in 26.0 and fixed in 26.1, secondary source.
- **DRM**: two searches found no statement on protected audio and taps. Meetings are not protected, so this matters little. **UNCONFIRMED**.
- **AirPods**: work, with the rate and mode changes in section 3.2.
- **Teams app**: no capture block found for taps. The mic may belong to its `.modulehost` helper.
- **macOS 26**: added `bundleIDs` and `processRestoreEnabled`.
- **macOS 27**: reports of a WebKit process change, a two-app start block and a screen-request regression. All **UNCONFIRMED** (sections 1.2, 1.5, 2).
- **Consent**: a tap shows nothing to other participants, and some places require everyone's agreement. Legal rules were not researched. Show a reminder.
- **Disk**: two 16 kHz mono 16-bit tracks are about 230 MB an hour uncompressed (32,000 bytes/s x 2 x 3600).

---

## 8. Changes this implies in Ehki

| Where | Change |
|---|---|
| `Resources/Info.plist` | Add `NSAudioCaptureUsageDescription`. Add `NSCalendarsFullAccessUsageDescription` only with the calendar feature |
| `Resources/Info.plist` line 17 | The mic text says Ehki "listens only while you hold the key". **Untrue once meetings exist.** Reword |
| Entitlements | Keep audio-input. Add calendars only with that feature |
| `MicrophoneRecorder.swift` | Meetings need buffer times, a level check, device-change handling and disk writing. Use a separate recorder so dictation stays simple |

**What the person sees**

1. Microphone: already granted. Orange dot.
2. **System audio recording: one new prompt.** Later under Screen & System Audio Recording. Purple dot.
3. Calendars, full access: optional.
4. Not needed: Screen Recording, Accessibility for capture, any audio driver.

---

## 9. Live tests, in order of risk

Each needs the user's agreement, since it records audio.

1. **Mic level during a call.** Built-in mic, `AVCaptureSession`, with Zoom, Teams, and Meet in Chrome and Safari. Once on speakers and once on headphones. Compare level and transcript with no call. Repeat with a headset mic. Decides the mic fork.
2. **If voice processing is needed**: how much quieter is the call, and does the far end still hear the user well?
3. **Permission check.** Chromium's write-back after allow, deny, later removal, and no answer for over 60 s. On macOS 26 and 27.
4. **One-hour call.** Watch for the tap turning to zeros, and confirm the rebuild works. Measure drift at the end.
5. **Zoom and Teams joining while the tap runs**, auto-start off.
6. **AirPods**: start with them, connect mid-call, disconnect mid-call.
7. **Speaker echo in Egyptian Arabic and English**: raw, speexdsp, LocalVQE `v1.4-AEC`, text de-dup. Score by words wrongly given to the user.
8. **Global tap hears each source**: Zoom, Teams, Slack, Meet in Chrome and Safari, FaceTime.
9. **Lid close, display sleep, `coreaudiod` restart.**
10. **No repeat permission prompt** after more than a month.
