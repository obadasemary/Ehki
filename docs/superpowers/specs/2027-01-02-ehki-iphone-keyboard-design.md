# Ehki on iPhone and iPad: app and keyboard

Plan only, 2 January 2027. Work starts after the first Mac release. Nothing here has run on an iPhone yet. All web sources were read on 2 January 2027; dates in the text are the sources' own.

**Labels:** *measured here* = on a Mac, for this plan. *Measured by others* = on their phones. *Published* = the maker's claim. *Guess* = ours, untested.

## Decided by Obada, 2 January 2027

- **iPhone and iPad**, as one app with its keyboard. The research below was done for iPhone only.
- **Accounts are for sync only**, with no Ehki sign-in for now. Apple through iCloud comes first, Google after it. Numbers are shared too. See [#34](https://github.com/obadasemary/Ehki/issues/34).
- **Speaking inside the keyboard is the main way.** Try every public way to keep it working before sending anyone to the app. The order is in [Keeping it in the keyboard](#keeping-it-in-the-keyboard).
- **The person chooses the listener, as on the Mac.** See [Choosing a listener](#choosing-a-listener).

**What iPad adds to the plan:** wide and floating keyboard layouts, the app beside another app on screen, and an iPad in the phase 0 test. Keyboard memory, the web page route and the app session are all unchecked on iPad.

## 1. Decisions first

1. **The keyboard can record in place, but only through a side door.** Apple still gives keyboards no microphone. Since 19 November 2026, apps get it through a hidden web page inside the keyboard. Apple has not promised to keep this working.
2. **Memory is the riskiest question, not recording.** The [trial](../../../tools/phone-trial/results.md) answered it: TinyASR fits in the keyboard. An iPad has plenty of room; an iPhone has about 49 MB to spare, so the keyboard must keep only one listener.
3. **Build two ways to speak.** *Speak in place* (the keyboard does everything) is the main way, now that TinyASR fits. The *app session* (Ehki listens, the keyboard types) ships with it from the first version, because it does not need the side door.
4. **The keyboard also needs real typing keys.** App Review does not allow a keyboard that is only a microphone button.
5. **Share words by file first, then by iCloud.** Use the person's private iCloud database. Ehki seals history with its own key before sending it. History stays off until they turn it on.
6. **Most of the Swift code can be shared.** Core and Library already compile for iPhone.

### Decisions for Obada

| # | Question | Recommendation |
|---|---|---|
| 1 | Use the web page route, knowing Apple may close it? | Yes, but never as the only way to speak |
| 2 | If TinyASR does not fit in the keyboard? | Ship the app session first. Use Apple's listener in place only if it passes our Egyptian test. Then consider a Core ML version of Cohere Nano |
| 3 | May Ehki keep the microphone on for a few minutes between dictations? | Yes: 5 minutes by default, started by the person, with a clear Stop. It shows the orange dot and uses battery |
| 4 | May the keyboard open the Ehki app? | No. Show "Open Ehki, then come back". It costs taps but follows the App Review text |
| 5 | Which typing keys? | Simple Arabic and English letters, numbers, delete, space and return. No autocorrect at first |
| 6 | Which iPhones and iPads? | iOS 26 and iPadOS 26 or later. Choose the oldest model after phase 0 |
| 7 | TestFlight or App Store first? | TestFlight, then the App Store. Both need the paid Apple Developer Program |
| 8 | iCloud? | Yes for words and shared settings, behind a switch. History has its own switch, off by default |
| 9 | Should Apple be unable to read synced history, for everyone? | Yes. Seal it with Ehki's own key, shared through iCloud Keychain. Words can use Apple's encrypted fields |
| 10 | Which iPhone can be used for phase 0? | The one used every day, plus an older one if possible |

## 2. How it looks

```text
+--------------------------------------------------+
|  Ready                         [ العربية | Auto ] |
|                                                  |
|                 (   Speak   )                    |
|                                                  |
|  ض  ص  ث  ق  ف  غ  ع  ه  خ  ح  ج                 |
|  ش  س  ي  ب  ل  ا  ت  ن  م  ك  ط                 |
|  ذ  ء  ؤ  ر  ى  ة  و  ز  ظ  د     [delete]       |
|  [123] [globe] [EN]   [   space   ]   [return]   |
+--------------------------------------------------+

While listening:
|  [ Cancel ]     |||  0:07  |||       [ Done ]    |
```

### Way A: speak in place

```text
tap Speak --> wait for the buzz --> speak --> tap Done --> text appears
             (the person never leaves the app)
```

### Way B: app session

```text
First time in a session:
open Ehki --> Start --> swipe back --> Speak --> speak --> Done --> text appears

While the session is on:
                                       Speak --> speak --> Done --> text appears
```

**Setup, once for both:** open Ehki, allow the microphone, then Settings > General > Keyboard > Keyboards > Add New Keyboard > Ehki. Open Ehki in that list and turn on Allow Full Access. In any app, hold the globe key and choose Ehki.

If the keyboard disappears before the text is ready, keep the text in Ehki and offer it when the keyboard returns. Never type it into another field by itself.

## 3. What a keyboard may do

| Area | Today |
|---|---|
| Microphone | Not available, even with Full Access. Apple's [current page](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard) lists it as missing and does not add it under Full Access; the [older guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html) (2017) says so directly |
| Memory | The system stops a keyboard that uses too much. Apple [says the limit varies](https://developer.apple.com/documentation/uikit/creating-a-custom-keyboard) and gives no number. Measured by others: about [177 MB on iPhone 17](https://github.com/nervouna/InkFlow/issues/355) (13 Dec 2026). Hex's guide says [60–90 MB, depending on the model](https://github.com/anomalyco/hex/blob/dev/ios/docs/dictation.md) |
| Network | Only with Full Access. Ehki's keyboard will not use it |
| Shared storage | Read only without Full Access; read and write with it |
| Opening its app | [App Review rule 4.4.1](https://developer.apple.com/app-store/review/guidelines/) (16 Oct 2026) says a keyboard must not open apps other than Settings. Some published keyboards do it anyway |
| Secure fields | iOS shows its own keyboard for passwords and phone numbers. Any app may also refuse other keyboards |
| Without Full Access | It must still type. Speaking can require Full Access; letters cannot |

### The side door

A hidden web page in the keyboard asks for the microphone, and the system's web engine records under the app's own permission. It uses public calls, but Apple does not document this use.

- [Raycast shipped it first](https://macfolio.com/news/third-party-voice-typing-on-iphone-finally-works-the-way-it-should-11a7127c) (19 Nov 2026). Wispr Flow's help now says its keyboard ["records in place"](https://docs.wisprflow.ai/articles/7453988911-set-up-the-flow-keyboard-on-iphone).
- There is a small [MIT example](https://github.com/stephancill/ios-keyboard-dictation).
- Starting takes about [0.4–0.7 seconds on iPhone 17](https://github.com/nervouna/InkFlow/issues/355), measured by others. Hence the buzz before speaking.
- KeyboardKit's makers [expect Apple may block it or reject updates](https://keyboardkit.com/blog/2026/11/20/raycast-has-solved-keyboard-dictation-without-main-app-round-trip) (20 Nov 2026).
- Lockdown Mode blocks it, and can [crash the whole keyboard](https://github.com/anomalyco/hex/issues/2364), typing included, unless handled.
- One failed start can [leave the page stuck](https://github.com/anomalyco/hex/issues/4671) (28 Dec 2026). Rebuild it after any failure.

### How Wispr Flow does it

Normal use: tap the microphone, wait for the buzz, speak, tap the checkmark. If recording in place is off or blocked, Start opens the Flow app, which records there.

- Its [limits](https://docs.wisprflow.ai/articles/7453988911-set-up-the-flow-keyboard-on-iphone): 5 minutes per recording, and [3 seconds to return](https://docs.wisprflow.ai/articles/3634682593-why-the-orange-dot-or-mic-indicator-stays-on-after-dictating-ios) if the person leaves while text is being prepared. After that the text goes to History.
- Its [idle session](https://docs.wisprflow.ai/articles/3634682593-why-the-orange-dot-or-mic-indicator-stays-on-after-dictating-ios) stops after 5 minutes by default.
- **Getting back:** since [iOS 26.4](https://docs.wisprflow.ai/articles/6269634092-adapting-to-ios-26-4) a keyboard cannot tell which app it is in. Flow returns by itself only when it knows the app; otherwise the person swipes right along the bottom edge. We found no public call for going back, so Ehki will ask for the swipe.

### Recording in the background

An app with background audio can continue after the person leaves if recording began while it was open. Calls can interrupt it, and closing the app ends it. Starting from the Action Button or Control Center is possible through [AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent), which requires a Live Activity.

### Keeping it in the keyboard

The keyboard tries these in order. In the first three the person stays where they are typing.

| Step | What happens | State |
|---|---|---|
| 1 | The hidden web page records | Started 52 of 52 times on each trial device |
| 2 | If it fails, the keyboard rebuilds the page and tries again by itself | To build and test |
| 3 | If it still fails and an Ehki session is on, Ehki records while the keyboard shows the same buttons | Worked once on each device after 5 minutes |
| 4 | If no session is on, the person starts one from the Action Button or Control Center, without opening Ehki | To test |
| 5 | Last: "Open Ehki, then come back" | To build |

One more test: ask for the microphone directly from the keyboard, without the web page. Apple says it is not available, so we expect a refusal, but it is cheap to check on each new iOS version. Private calls stay out: they would get the app refused.

### App Review risk

| Part | Risk | Why |
|---|---|---|
| Web page recording | High, unknown | Undocumented. We found no published approval or rejection, though App Store apps use it |
| Microphone on between dictations | Medium | Rule 2.5.4 limits background use to its purpose; 2.5.14 needs consent and a clear sign |
| Keyboard opens Ehki | Medium | Against the text of 4.4.1, so we avoid it |
| Typing keys, no network, no tracking | Low | This is what 4.4.1 asks for |

## 4. Which listener

### The memory sum

| Item | Memory | Label |
|---|---|---|
| Keyboard limit, iPhone 17 | about 177 MB | Measured by others |
| [Keyboard with the web page](https://github.com/anomalyco/hex/pull/1999), iPhone 17 Pro | about 58 MB, leaving about 118 MB | Measured by others |
| TinyASR, one language | about 120 MiB (126 MB) | [Published](https://github.com/dkaraush/tinyasr) |
| TinyASR Arabic, loaded | 83 MB | Measured here |
| TinyASR Arabic, after one 12-second clip | 135–159 MB | Measured here |
| TinyASR Arabic, live text while speaking | 240–288 MB | Measured here |

The Mac figures come from one synthetic clip and are only a hint. Still, the sum is already over the limit, before older phones or a second language.

### Candidates

Ehki's own check scored conversational lines kept, out of 100: Cohere 2B 92, Nano 78, TinyASR 73. English words written in English letters: 84%, 66% and 12%. See [the listener check](../../research/2027-01-01-listener-check.md).

| Listener | Size and memory | Speed on iPhone | Licence | Where it could run |
|---|---|---|---|---|
| **TinyASR** | 48 MB Arabic, 93 MB with everything (measured here) | Not measured on iPhone; 48 times faster than speech on a Galaxy Z Fold7 (published) | Apache-2.0 | App: yes, guess. Keyboard: unlikely as it is |
| **Cohere Nano** | About 0.5 GB file. App memory 0.9 GB in [one version](https://github.com/zlichtman/TranscribeKit); peak 63–66 MB in [another](https://whispernotes.app/research/cohere-transcribe-2-nano-core-ml) on iPhone 12 mini (14 Dec 2026) | 80 s of speech in 1.2–1.6 s on iPhone 12 mini; first load 52 s (measured by others) | Model Apache-2.0 | App: likely. Keyboard: possible, guess |
| **Cohere 2B** | About 2.2–2.4 GB file, 2.6 GB memory (published) | 1 min of speech in 2.2 s on iPhone 16 Pro Max (published) | Model Apache-2.0 | App only, on phones with 8 GB |
| **Apple's listener** | [15–20 MB](https://github.com/nervouna/InkFlow/issues/355) in a keyboard; the model runs outside it (measured by others, Chinese) | Keeps up with speech (measured by others) | Part of iOS 26 | Both. [Arabic is listed](https://www.apple.com/ios/feature-availability/) for Saudi Arabia and the UAE, not Egypt. Quality on our speech is unknown |
| **QwenCleo** | 2.5 GB, needs a helper program | Not measured | Not checked for iPhone | No |

- TinyASR at Ehki's pinned version **compiles** for iPhone (checked here). It has not been run on one.
- An [open iPhone keyboard using TinyASR](https://github.com/kapunakap/tinyasr-ios) keeps its app listening in the background. It supports English and Croatian, and its latest version was tested only in the simulator. It supports Way B, not TinyASR inside a keyboard.
- TinyASR is [built to stop the whole process](https://github.com/dkaraush/tinyasr/blob/82df8aaa266baacd80f54f80459028dd24e55b31/Cargo.toml) on an internal error. In a keyboard, that closes the keyboard.
- TranscribeKit's code licence adds a "no Claude" condition, so Ehki will not use that code. We have not confirmed that another ready Nano version for iPhone has a usable licence.

**Which iPhones**

| Listener | What we know |
|---|---|
| TinyASR | No Arabic result on any iPhone. In an app, English ran on iPhone 14 Pro |
| Nano | In an app, ran on iPhone 12 mini and 16 Pro Max |
| Cohere 2B | 8 GB phones, such as iPhone 16 Pro Max |
| Apple's listener | Phones with iOS 26 |
| Any listener in the keyboard | iPhone 16 and 17 have the best chance ([177 MB reported](https://github.com/FluidInference/FluidAudio/issues/1179)). Older ones are unknown |

### Choosing a listener

Settings on the phone offers the same kind of choice as the Mac, with the time and the download size written beside each one. There are two choices, because the keyboard has less room than the app.

| Where | Starts with | Can also choose |
|---|---|---|
| In the app | TinyASR, ready at once | Cohere 2B, a 2.35 GB download |
| From the keyboard, iPad | TinyASR | Cohere 2B, while an Ehki session is on |
| From the keyboard, iPhone | TinyASR | Cohere 2B while a session is on, marked slow, only if the last iPhone test passes |

- A device that cannot run a listener does not show it. Cohere 2B has run only on the two trial devices so far. In the app it is offered on iPads with the same graphics family as those two (Apple 9 or newer) and about 8 GB of memory, and hidden everywhere else.
- If Cohere is chosen for the keyboard and no session is on, the keyboard uses TinyASR and says so.
- QwenCleo is not offered: it needs a helper program, which iOS does not allow.
- Nano and Apple's listener may join later, if they pass the Egyptian speech test.

## 5. Sharing data without our own server

| Way | Good for | Verdict |
|---|---|---|
| **Export and import a file** | Words and settings. Works with no Apple account | Build first, keep forever |
| **iCloud private database** | Words, settings, history | **Use this**, with encrypted fields |
| iCloud key-value store | Small settings, up to 1 MB | No. Apple says [not to keep personal data](https://developer.apple.com/documentation/foundation/nsubiquitouskeyvaluestore) in it |
| **Key in iCloud Keychain** | Sealing history ourselves | **Use for history** |

Only the app talks to iCloud. It leaves a copy of words and settings in shared storage for the keyboard. Apple's [CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5) does the sending; resolving conflicts is our job.

**Why history needs its own key:** [encrypted fields](https://developer.apple.com/documentation/cloudkit/encrypting-user-data) are end-to-end encrypted [only if the person turned on Advanced Data Protection](https://support.apple.com/en-us/102651) (5 Jan 2026). Most people may not have. iCloud Keychain is always end-to-end encrypted, so a [history key shared there](https://developer.apple.com/documentation/security/ksecattrsynchronizable) keeps Apple out for everyone. The cost: if iCloud Keychain is off, history sync stays off, and if the key is lost, the iCloud copy is rebuilt from a device. This key is separate from each device's local one.

**Shared:** words, word packs, language, "write in English", listener choice where the device supports it, and daily numbers. **Not shared:** Mac keys, microphone, Dock choice, models, recordings.

### Numbers from every device

Obada wants the numbers on the phone and the Mac to be one. Today Ehki counts them from the history on each Mac, and history stays on its device unless the person shares it. So each device also sends a small daily total: words, dictations, speaking and waiting time, and Arabic and English letters. It holds no text and no app names.

- Each device writes only its own days, so two devices never overwrite each other. The Numbers page adds them up, and can show one device alone.
- If history is shared too, each device still counts only what was spoken on it, so nothing is counted twice.
- "Delete all history, everywhere" also deletes the daily totals.
- Totals use the same encrypted fields as words.

### What the Mac app needs

- iCloud, push and shared keychain entitlements, an iCloud container, and a Developer ID provisioning profile inside the app. [Apple's table](https://developer.apple.com/help/account/reference/supported-capabilities-macos/) allows iCloud with Developer ID, so the Mac App Store is not needed.
- The iPhone app must come from the same Apple team and use the same container.
- Claiming iCloud without a matching profile [stops the app from opening](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles). So `make app` keeps today's plain entitlements, and only the official release adds iCloud.
- **People who build it themselves without a paid account** lose nothing they have today. They see no iCloud switch and use the file instead. With a paid account they can use their own container, which does not share with the official app.

### Conflicts and deletions

| Case | Rule |
|---|---|
| Same word changed on both | The later change wins; the "heard as" lists are joined |
| Same setting changed on both | The later change wins |
| Word deleted on one device | Keep a small deletion mark for 90 days, so an old device does not bring it back |
| Deleted here, changed there | The later action wins |
| One history item deleted | Deleted everywhere. Deletion always wins |
| Delete all history | Ask "this device" or "everywhere". Everywhere also leaves a mark, so an offline device clears its copy |
| History limit, such as 30 days | The shortest limit applies to the iCloud copy |
| History sync turned on | Ask whether to send old items or only new ones |
| History sync turned off | Stop, keep local items, and offer to delete the iCloud copy |
| iCloud keys reset, or history key lost | Rebuild the iCloud copy from the device |
| iCloud data deleted from Settings | Stop and ask. Never delete local data by itself |

Device clocks can be wrong, so "later" is not perfect. That is acceptable for words and settings.

## 6. Code we can share

Checked by compiling against the iPhone SDK, with iOS 18 as the target.

| Module | Result | What must change |
|---|---|---|
| **EhkiCore** | Compiles unchanged | Nothing. iPhone brings its own recorder and text inserter |
| **EhkiLibrary** | Compiles unchanged | Use the shared folder. Add a changed date, a device and deletion marks. App name stays empty, as the keyboard cannot know it |
| **EhkiEngines** | TinyASR parts compile; the whole does not | iPhone has no helper programs. Put those parts behind a small interface, and run Cohere inside the app |
| **CTinyASR** | The library compiles for iPhone | `make engines` must also build it for iPhone; the package must list iOS |
| **Cohere runtime** | The built framework already includes iPhone | Move the loading code out of the Mac helper |
| **Words and History stores** | In the Mac app today | Move to a shared module; give each word a changed date |
| **Settings store** | Tied to the Mac | Split shared settings from Mac ones |
| Screens, keys, pasting | Mac only | New for iPhone |

## 7. Phases

Sizes are rough guesses relative to each other, not dates.

### Phase 0: throwaway test on a real iPhone and iPad (small)

One app and one keyboard with one button. This needs temporary Apple identifiers, so ask Obada before creating them.

| Question | Go | Stop |
|---|---|---|
| Does a listener fit in the keyboard, with the web page loaded? Run 20 dictations in a row, including 60-second ones | Peak leaves at least 30 MB free, no closures | Any closure for memory |
| Is it good enough on Egyptian speech with English words? | No worse than TinyASR on Ehki's check | Clearly worse |
| How long from Done to text, for 10 seconds of speech? | Under 2 seconds | Over 4 seconds |
| Does recording start reliably in Messages, Notes, Safari and a chat app? | 49 of 50 starts | Under 45 of 50 |
| Does the app session last 5 minutes in the background and then listen? | Yes, 10 of 10 | It is stopped by iOS |

Test TinyASR Arabic first, without live text, then Apple's listener. Try Nano only if a version with a usable licence exists. Results between Go and Stop go to Obada.

**Result, 2 January 2027, on an iPhone 15 Pro Max and an iPad Pro 11 (M4):** go for both ways. Recording started 52 of 52 times on each device, and text came in under 2 seconds. Open points: the app session worked after 5 minutes, but was tried once on each device and not ten times; 60 seconds of live speech in the keyboard, older devices, and TinyASR on Ehki's own Egyptian check are untested. One closure in the first build was not seen again after a fix. Numbers: [results](../../../tools/phone-trial/results.md).

**Cohere 2B, same day and devices:** it runs well in the app on both, with the same words as on the Mac. In the background iOS refuses the graphics chip. On the processor an iPad needs about 3 seconds for 10 seconds of speech, an iPhone about 10. So the iPhone keyboard stays on TinyASR, and the app can listen again with Cohere. On an iPad, Cohere through an open session is possible. Numbers: [results](../../../tools/phone-trial/cohere-results.md).

**If nothing fits:** build Way B only. **If the app session fails:** stop and rethink, because there would be no safe base.

### Then

| Phase | What the person gets | Size |
|---|---|---|
| **1. App** | Speak in Ehki, copy the text, keep words and history, import words from the Mac | Medium |
| **2. Keyboard** | Typing keys and Way B in any app that allows keyboards. Way A too, if phase 0 passed | Large |
| **3. Words everywhere** | Words and settings shared through iCloud | Medium, includes Mac work |
| **4. History everywhere** | History sync, off until turned on | Medium |
| **5. Better listening** | Cohere in the app on strong phones; Nano in the keyboard if it fits | Large, uncertain |

TestFlight starts in phase 1. Try App Review at the end of phase 2, before building more on top.

## 8. Main risks

| Risk | What we do |
|---|---|
| Apple closes the web page route | Way B stays complete, and the keyboard switches to it |
| No good listener fits the keyboard | Phase 0 finds out before the real work |
| The microphone staying on worries people | Started by hand, short limit, visible Stop, clear words |
| App Review refuses it | Submit early; Way A can be switched off in a build |
| Older iPhones have less memory | Check free memory before speaking; offer Way B |
| Sync loses or revives words | File export stays; test two devices offline before release |

## 9. Not checked

- Anything on an iPhone or iPad: memory, speed, recording, background time or Egyptian quality.
- The web page route on iOS newer than 27.2.1; we found no clear report.
- Whether Cohere can run while the app is in the background, where iOS may limit the graphics chip.
- iCloud between a Developer ID Mac app and an iPhone app. Apple's tables allow it; we have not tried it.
