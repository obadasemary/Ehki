# Phone trial

A throwaway app and keyboard for phase 0 of the [phone plan](../../docs/superpowers/specs/2027-01-02-ehki-iphone-keyboard-design.md). It answers one question: can Ehki listen inside an iPhone or iPad keyboard? It is not part of the Mac app and shares no build with it.

It keeps numbers only. Sound is used as it arrives. In Way B the text waits in the shared keychain for at most 10 seconds, until the keyboard types it.

## Build

Needs Xcode 27.3 in `/Applications/Xcode-27.3.app` (or set `DEVELOPER_DIR`) and Rust with the `aarch64-apple-ios` and `aarch64-apple-ios-sim` targets.

```sh
./prepare.sh
./build.sh simulator
TRIAL_IDENTITY=<certificate SHA-1> TRIAL_PROFILE=<development profile> ./build.sh device
```

`prepare.sh` builds TinyASR at the revision the Mac app uses and makes a synthetic Arabic clip with the Mac's own voice. Nothing it makes is committed.

`build.sh device` signs with exactly the certificate you name and stops if it, or the built app, does not belong to `EHKI_TEAM`. A wildcard development profile is enough: the app and keyboard share through a keychain group, so there is no app identifier or app group to create.

## What it measures

| Test | Who starts it | What happens |
|---|---|---|
| Memory | "ابدأ اختبار الذاكرة" in the app | The keyboard runs 20 dictations of 10 and 60 seconds from synthetic clips; the 60-second one has no pauses, at 8 times normal speed, then 3 of 10 seconds at normal speed. The web page is loaded and sends its usual messages, but the microphone stays off |
| Live voice | "اتكلم" in the keyboard | Records through the web page, types the text, and writes the time from Done |
| Starts | "جرّب التسجيل 13 مرة" in the keyboard | Starts and stops the microphone 13 times and counts the ones where audio began to arrive, silent or not |
| App session | "ابدأ جلسة الـ 5 دقايق" in the app | The app keeps the microphone on in the background; the keyboard asks it to listen after 5 minutes |

Opening the app with `--app-clips` runs the clip in the app itself. `--clips tiny,tinySlim,apple` starts the memory test for the listeners named, and `--live` picks the listener for live voice. Memory numbers from the simulator say nothing about the limit on a device.

## Cohere 2B

A second app, `Cohere/`, runs the Mac app's Cohere model on the device. It asks for no permission and needs no taps: it starts from launch arguments, closes itself, and writes its numbers to a file. See [the results](cohere-results.md).

```sh
EHKI_ENGINE=<folder with TranscribeCpp.xcframework> ./cohere.sh mac
EHKI_ENGINE=<folder> TRIAL_IDENTITY=<certificate SHA-1> TRIAL_PROFILE=<development profile> ./cohere.sh device
./cohere-run.sh <device identifier>
```

`cohere-run.sh` needs the device unlocked and free for about 10 minutes. It copies the model if it is missing, loads it, puts a second copy of the trial in front, dictates at a normal pace from behind, collects the numbers into `build/results/`, lists the names of any new system reports about the trial, then removes both apps and the model. Add `--keep` to leave them. If the device is locked it starts nothing.

## Remove it

Press "امسح كل الأرقام" first, because keychain items outlive the app. Then delete Ehki Trial; its keyboard goes with it.

The web page part is adapted from [ios-keyboard-dictation](https://github.com/stephancill/ios-keyboard-dictation) (MIT, see `Licenses/`).
