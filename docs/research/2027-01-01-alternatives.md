# Alternatives to Ehki: interface and meetings

Checked 2027-01-01. Public pages, public repositories and Apple's SDK headers only. No account was created and no product was
installed or tried, so **everything about a product is its maker's claim** unless it says otherwise.

- **UNCONFIRMED**: only a secondary source, one person's report, or an inference.
- **Measured here**: run on this Mac (M4 Pro, 48 GB, macOS 26.7.3) with synthetic speech. See section 7.
- Prices are US dollars per person per month.

This page is the comparison. The full findings, with a source beside every fact, are in `details/`:
[interface](details/interface.md), [meetings](details/meetings.md), [audio capture](details/capture.md), [models](details/models.md).

## 1. What we learned

1. **Recording on the Mac without a bot is now the normal design.** Wispr, Granola, Notion and every current open-source Mac app we
   looked at do it. Bots are getting harder on Zoom, Meet and Teams (section 4).
2. **Ehki is not alone.** Two free MIT apps already do dictation and meetings on the Mac: Muesli and Yogurt. What we did not find is a
   local app that publishes its accuracy on Egyptian Arabic mixed with English.
3. **The listener matters more than the app around it**, and the published numbers disagree with our own seven clips. It has to be
   measured on public Egyptian-English recordings before meetings are built on it.
4. **Capture is feasible with one new permission**, for system audio. The largest unknown is whether Ehki's own microphone stays
   loud enough while a call app is using it.
5. **Notes can look right and be wrong.** In our own test a local model quoted every line correctly and still invented two due dates
   and an owner.

## 2. Interface: Wispr Flow and Estarsel

| | Wispr Flow | Estarsel |
| --- | --- | --- |
| Sidebar | Home, Insights, Dictionary, Snippets, Style, Transforms, Scratchpad; then invite, free month, Settings, Help ([July 2026 image](https://cdn.prod.website-files.com/682fa12727f78b943ed45584/6a5546256f3274b2b7716a4b_CleanShot%202026-07-13%20at%2013.09.32.png)). An [October image](https://cdn.prod.website-files.com/682fa12727f78b943ed45584/6ad6374a4e48552bfc782017_ui_dark_dictation_480x240.png) starts with Dictation and Notetaker. Today's full list is UNCONFIRMED | Home, History, Vocabulary, Settings. An **English / As spoken** switch sits below, always visible (seen in blurry frames of the [founder's video](https://www.youtube.com/watch?v=ABdKNjApdIs)) |
| Home | Dictations by day; search; copy, play, retry, undo AI edit ([guide](https://docs.wisprflow.ai/articles/5096240724-navigating-the-wispr-flow-app-desktop-ios-and-android)) | One large number, four small ones, a week chart, recent dictations with **Fix a word** ([release notes](https://estarsel.ai/changelog)) |
| Fixing a word | Dictionary entry with **one** misspelling ([Dictionary](https://docs.wisprflow.ai/articles/4052411709-teach-flow-your-words-with-the-dictionary)) | Click the wrong word in the sentence, type the right one, several "heard as" spellings, a note, and When it fits or Always ([vocabulary](https://estarsel.ai/context-aware-vocabulary)) |
| Settings | A box over the window with its own sidebar | Four cards, most used first; known only from text |
| First run | About 12 steps, account required, ends in practice dictations ([setup](https://docs.wisprflow.ai/articles/3152211871-setup-guide)) | Sign in, two permissions, then a real dictation that names the microphone and shows a bar moving with the voice |
| Pill | Resting, recording, processing; hands-free adds cancel and finish; cancel offers **Undo**; failure offers **Retry** ([hands-free](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free)) | Dot, wave, timer and a badge with the output language |
| Where speech goes | Cloud always ([data controls](https://wisprflow.ai/data-controls)) | Its server, then US companies ([privacy](https://estarsel.ai/privacy)) |
| Price | Free 2,000 words a week; Pro $15 ([pricing](https://wisprflow.ai/pricing)) | $10 plus tax after a free week ([pricing](https://estarsel.ai/pricing)) |
| Arabic and English in one sentence | Its own pages disagree: [one language per dictation](https://docs.wisprflow.ai/articles/3191899797-use-flow-with-multiple-languages) or [mix them](https://docs.wisprflow.ai/articles/3152211871-setup-guide) | Its main purpose; no published accuracy ([comparison](https://estarsel.ai/wispr-flow-arabic)) |

**Praise.** Wispr: fast, accurate, works everywhere (4.8 on the [App Store](https://apps.apple.com/us/app/wispr-flow-ai-voice-dictation/id6497229487)).
Estarsel: the idea, the design, Arabic that works. Estarsel is three weeks old, and the only evidence is comments under the founder's
video, which lean towards their followers.

**Complaints.** Wispr: outages, failed pastes, cleanup that changed words (Wispr [admitted it](https://wisprflow.ai/whats-new) in June
2026), privacy and price. One engineer's logs show a missed key release that then
[blocked 145 presses of the space bar](https://wensenwu.com/thoughts/wispr-flow-investigation) (UNCONFIRMED by anyone else). Estarsel:
$10 is a lot for some; people ask for ready word lists, Linux and open source.

**Others with one better idea**

| App | Licence | Idea |
| --- | --- | --- |
| [Superwhisper](https://superwhisper.com/docs/get-started/history) | Closed | Home is one card (key, microphone, stats) above the day's dictations; each item switches between raw and cleaned text |
| [TypeWhisper](https://github.com/TypeWhisper/typewhisper-mac) | GPL-3.0 | Word packs that switch on and off. Also a warning: 19 entries in its settings sidebar |
| [Handy](https://github.com/cjpais/Handy) | MIT | One shortcut that both holds and taps; stays small on purpose |
| [VoiceInk](https://github.com/Beingpax/VoiceInk) | GPL-3.0 | If pasting fails, the text stays on the clipboard |

Code under GPL-3.0 cannot be copied into an MIT app. Ideas can.

**Take:** the four-item sidebar, the visible output switch, fixing a word inside its sentence, a first run that ends in a real dictation,
Undo after Esc, raw and cleaned text side by side, word packs.
**Leave:** long sidebars, settings in a second sidebar, invites, streaks and milestones, data sharing on by default, silent heavy editing.

## 3. Meetings

| Product | Bot or on the Mac | Local or cloud | Egyptian mixed with English | Who said what | Notes and tasks | Calendar | Price | Licence |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [Wispr Notetaker](https://wisprflow.ai/notetaker) | On the Mac | Cloud | Arabic listed, no claim for the mix | Names | Yes | Google, Outlook | Free / $15 | Closed |
| [Granola](https://docs.granola.ai/help-center/taking-notes/transcription.md) | On the Mac | Cloud | Arabic listed; several languages in a meeting; no dialect claim | Me / Them, names with permission | Yes | Yes | Free / $14 | Closed |
| [Muesli](https://github.com/Muesli-HQ/muesli) | On the Mac | Local; AI notes optional and hosted | Choice of models, no Egyptian figure | Yes, on the system track | Yes | macOS Calendar | Free | MIT |
| [Yogurt](https://github.com/FrigadeHQ/yogurt) | On Mac, Windows, Linux | Local | Cohere Nano for Arabic, no Egyptian figure | Names from Zoom, Teams, Meet | Yes | Yes | Free | MIT |
| [OpenOats 2](https://github.com/yazinsai/OpenOats) | On the Mac | Local | Cohere Nano; says "dialect meetings were not measured" | Mic / System | Yes | No | Free | MIT |
| [Anarlog](https://github.com/fastrepl/anarlog) (was Hyprnote, then Char) | On the Mac | Local or cloud | Built-in local model has no Arabic | Yes | Yes | Yes | Free / paid cloud | MIT, except `enterprise/` |
| [Meetily](https://github.com/Zackriya-Solutions/meetily) | On Mac, Windows, Linux | Local or cloud | Whisper; open complaint about Arabic | Paid edition | Yes | "Coming soon" | Free / $10 | MIT |
| [Modwen](https://github.com/AbdullhRtima/modwen) | On the Mac | Local | Built for Arabic; alpha, 9 stars, no benchmark | Yes | Yes | Not found | Free | Apache-2.0 |
| [Echo](https://www.meetwithecho.ai/) | On the Mac, phone | Cloud | Claims Egyptian and mixing | Yes | Yes | Yes | Free 30 min / AED 149.99 a year | Closed |
| [Qarar](https://getqarar.com/en/) | Browser tab or Mac | Cloud | Claims the mix; Egyptian accuracy "being measured" | Yes | Yes | Not found | 4 meetings free | Closed |
| [Mehwar](https://nabriqapp.com/) | On Mac, Windows | Cloud | Claims the mix | Me / other side | Yes | Not found | EGP 149 an hour | Closed |
| [Google Meet notes](https://workspaceupdates.googleblog.com/2026/12/take-notes-for-me-and-meeting-transcripts-in-Google-Meet-expand-to-25-languages.html) | Built in | Cloud | Arabic (Egypt), but one language a meeting | Not checked | Yes | Yes | In paid plans | Closed |
| Otter, Fireflies, Fathom, tl;dv, Read AI | Mostly bots | Cloud | No claim for the mix | Partly checked | Yes | Partly checked | Free to about $39 | Closed |

More rows and every price source: [details/meetings.md](details/meetings.md).

**The flow worth borrowing**

1. A reminder or "an app is using the microphone", then one click. Nothing records by itself. (Granola)
2. A ready message to tell the others. (Granola)
3. A small indicator and a notepad. Two tracks saved to disk as they come. OpenOats
   [dropped live transcription](https://github.com/yazinsai/OpenOats/issues/752) as "heavy, dated and fragile".
4. Stop when the call ends, or ask after a long silence.
5. Transcribe each track in one pass after the meeting; separate speakers on the other side's track only. (OpenOats, Muesli)
6. Summary, decisions, next steps. Each line opens what was said. Your own notes look different from the AI's. (Granola, Wispr, Qarar)
7. Egyptian stays as spoken, English in English letters, notes in the language you pick. (Qarar)

### Should Ehki exist for this at all?

| | Muesli | Yogurt |
| --- | --- | --- |
| Overlap with Ehki | Dictation, meetings, ChatGPT sign-in, Claude Code, TinyASR, Cohere 2 | Dictation, meetings, local notes, Arabic right-to-left interface |
| Size and stack | About 17 MB of Swift source, against about 3,600 lines in Ehki | A desktop web app, about 9 MB of TypeScript |
| Scope | Also video recording, screen history, controlling the computer, iCloud sync | Meetings first |
| Arabic | No interface translations found in the repository | Interface yes. Listener is Cohere Nano, which Cohere's own test puts at [42% word errors](https://arxiv.org/html/2612.19230) on Arabic mixed with English. A user of Egyptian meetings [asks for better Arabic](https://github.com/FrigadeHQ/yogurt/issues/252) |
| Dictating in Arabic and writing English | One of its models translates 25 languages; Arabic not confirmed | Not found |

Both are good. Ehki's reason to exist is Egyptian mixed with English done properly, in a small app with an Arabic interface. If the
listener test (section 5) finds nothing clearly better than what Yogurt ships, that reason is weak for meetings.

## 4. The other reading: a bot that joins the call

| Platform | What it takes |
| --- | --- |
| Zoom | Its docs say the Meeting SDK "[does not support bots or AI notetakers](https://developers.zoom.us/docs/meeting-sdk/)" and point to a paid stream. Outside meetings need a [token tied to someone present](https://developers.zoom.us/blog/transition-to-obf-token-meetingsdk-apps/) |
| Google Meet | The Meet Media API [stops on 2027-01-15](https://developers.google.com/workspace/meet/release-notes?hl=en). What is left is driving a browser that a host must admit |
| Teams | C# on Windows Server in Azure, [with a public address](https://learn.microsoft.com/en-us/microsoftteams/platform/bots/calls-and-meetings/requirements-considerations-application-hosted-media-bots). Outside bots [need approval by default](https://learn.microsoft.com/en-us/microsoftteams/manage-external-bots) |
| Renting one | [Recall.ai](https://www.recall.ai/pricing) $0.65 an hour with text, [Vexa](https://vexa.ai/pricing) $0.50, [Attendee](https://attendee.dev/pricing) $0.35 to $0.50 |

| | On the Mac | Bot |
| --- | --- | --- |
| Works with | Any call app, FaceTime, a talk in a browser | Supported platforms, when admitted |
| Audio | Stays on the Mac | Goes through a server |
| You must be there | Yes | No. This is a bot's one real advantage |
| The others know | Only if you tell them | They see it join |
| Names | Me and the others; voices need separating | Exact, from the platform |
| Cost | Nothing | A server or $0.35 to $0.65 an hour |

No official way was found to join outside meetings without a server. A bot does not fit an app whose promise is that audio stays on the Mac.

## 5. Listening to an hour

| Listener | Licence | Arabic mixed with English | An hour on a Mac | Main doubt |
| --- | --- | --- | --- | --- |
| TinyASR (in Ehki) | Apache-2.0 since 2026-12-29 | 0 of 17 English terms in English letters on our clips; the word list fixes them. No published figure | 36 s, 0.4 GB (measured here, synthetic) | Long files: [speech lost after a pause](https://github.com/dkaraush/tinyasr/issues/107), with a fix on 2027-01-01 that is in our pinned version since [#3](https://github.com/obadasemary/Ehki/issues/3). The upstream report is still open |
| QwenCleo (in Ehki) | Apache-2.0 | 20.75% on its [author's own clips](https://huggingface.co/mohammedaly22/QwenCleo-ASR); lost to TinyASR on our seven | About 2.5 min (measured here, synthetic) | No punctuation, no word times; its card warns about far and noisy audio |
| [Cohere Transcribe 2, 2B](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) | Apache-2.0 | [21.02%](https://arxiv.org/html/2612.19230), best open result, run by Cohere, not stated to be Egyptian | About 3.7 min on an M1 (derived, UNCONFIRMED) | Compared with QwenCleo here later the same day, in the [listener check](2027-01-01-listener-check.md): Cohere keeps the meaning of 92 of 100 conversational lines against 65, and writes 84% of English words in English letters against 70% |
| [Jais-ASR](https://huggingface.co/IFM/Jais-ASR) | Apache-2.0 | Has an Egyptian setting and a mixed mode; no figure for that mode | No figure; about 5 GB | Needs a patched llama.cpp |
| Whisper large-v3 | MIT | 72.11% in Cohere's test | | Invents text in silence |
| Apple | System | No Arabic in SpeechTranscriber on macOS 26.7.3; `ar-SA` only in DictationTranscriber | | |

**First candidate to add: Cohere Transcribe 2 (2B)**, tested against the two Ehki has. Public test sets exist, so nobody needs to record
anything: [300 Egyptian-English clips](https://huggingface.co/datasets/Perle-ai/ASR_Code_Switch) (tagged MIT, chosen to be hard),
[ArzEn](https://huggingface.co/datasets/marioraafat10/arzen-clean) conversations, and
[Hush-Bench](https://huggingface.co/datasets/udgamlabs/hush-bench) for silence. Check each licence first; the ArzEn copy is tagged by a
re-uploader.

Score meaning and script separately: one paper shows that spelling "deadline" in Arabic letters
[inflates the gap between engines about three times](https://arxiv.org/abs/2605.19069).

**Who is speaking.** [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache-2.0, Swift) with
[Nemotron-3-Diarization](https://huggingface.co/FluidInference/nemotron-3-diarization-coreml) (OpenMDW-1.1): up to 8 voices, about 9.5%
error on English meetings by its author's test. **No Arabic result exists for any option.** Apple has none.

**Battery.** No published figure for an hour of this on a Mac.

## 6. Capturing the call on macOS 15 and later

| | Core Audio process tap | ScreenCaptureKit |
| --- | --- | --- |
| Asks for | System audio only | Screen and system audio |
| Asks again over time | Not expected, UNCONFIRMED | Yes |
| FaceTime and phone calls | Yes | Silent, per [Minutes](https://github.com/silverstein/minutes/blob/main/docs/plans/2026-10-28-core-audio-tap-call-capture.md) |
| Public way to check permission | No. Refusal gives silence, not an error. Chromium has a [workable check](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/media/audio/mac/catap_audio_input_stream.mm) | Yes |
| Side effect | Purple dot | One report of hidden notifications |

**Choice: a process tap for the other side, and a separate microphone stream for you.** Two tracks tell you from the others without any
model. The tap hears the whole Mac, so music and alerts are recorded too, and it cannot pick one browser tab.

What can go wrong:

- **Ehki's microphone may go nearly silent during a call.** Two independent reports say the built-in microphone becomes very quiet for
  other apps when a call app uses Apple's voice processing. [One measured](https://github.com/scosman/Biscotti/blob/main/specs/research/audio/mic_capture_level_findings.md)
  the same API Ehki uses; the other is a [Mozilla bug](https://bugzilla.mozilla.org/show_bug.cgi?id=1896938#c22). Whether it happens on
  this Mac is UNCONFIRMED, and one test call answers it.
- **Muting in Zoom does not mute Ehki.**
- On speakers, the others' voices enter your microphone. Cancel the echo after the call, using their track as the reference:
  [LocalVQE](https://github.com/localai-org/LocalVQE) (Apache-2.0) first, speexdsp as the baseline. Headphones avoid it.
- The tap can turn to silence in the middle of a meeting, and a Bluetooth headset can change the rate. Both need detecting and rebuilding.
- Closing the lid stops recording. Nothing prevents that.

Code we can reuse: Anarlog's [`tools/meeting-capture`](https://github.com/fastrepl/anarlog/tree/main/tools/meeting-capture) (MIT, Swift,
macOS 15+, with tests) is the closest match; [pasrom/meeting-transcriber](https://github.com/pasrom/meeting-transcriber) (MIT) has the best
written evidence on failures. Do not copy from Biscotti (not open for reuse), Parrot or EnviousWispr (GPL).

## 7. Measured here

Run 2027-01-01 on this Mac, plugged in, with macOS's synthetic Arabic voice and a made-up 14-line meeting. No microphone, no private
recording, no installed app was used. **These show speed and memory only, not accuracy on real meetings.**

| Test | Result | What it does not show |
| --- | --- | --- |
| TinyASR, one 55 s clip repeated to one hour | 36 s on 4 threads, 89 s on 1; peak 383 MB and 312 MB; CPU energy 522 J (about 0.15 Wh) | Only one voice and one text. The energy is the processor only, estimated by macOS, not a battery test. Measured before the long-file fix, which Ehki's pinned version now has |
| TinyASR, speech, 20 s of near silence, speech | Nothing lost | One case. It does not clear the reported bug |
| QwenCleo, 32 pieces of 28 s | 38 s, so about 2.5 min for an hour of speech | Real speech may be slower |
| QwenCleo memory | 1.3 GB by `footprint`; the phase 1 design says about 3.1 GB | The two were measured differently, and this one leaves out the model, which is mapped from disk. Plan for 3.1 GB. It grew with use until 2027-01-02: see the [listener check](2027-01-01-listener-check.md) |
| Jais 3 7B writing notes for 14 lines | About 1 minute, because it reasons at length first and the switch to stop that did not work | |
| Jais reading a 16,000-token transcript | 51 s before writing the first word; 5.1 GB | An hour is about 20,000 to 26,000 tokens (estimate). Full notes for an hour were **not** measured |

**What Jais wrote.** All 11 items had a real quote from the right line, it did not answer the question planted in the text, and it left
the unassigned task without an owner. But:

- it invented two due dates ("في أقرب وقت" and "قبل نهاية اليوم") that nobody said
- it gave a task to speaker 2, who had only said "محتاجين نبص في الـ docs"

A check that the date appears in the quoted line would catch both dates. The wrong owner would pass any such check, because that speaker
is real. So quotes alone do not make notes honest.

## 8. Recording and the law in Egypt

Not legal advice; an Egyptian lawyer should confirm it.

- [Penal Code article 309 bis](https://sherloc.unodc.org/cld/en/legislation/egy/criminal_code/book_two_-_part_7/article_309_bis/article_309_bis.html)
  punishes recording private talk without consent. Consent is presumed when it happens in a meeting within sight or hearing of those
  present. Whether a silent recording of an online call gets that presumption is UNCONFIRMED.
- The [data protection law](https://eg.andersen.com/wp-content/uploads/2026/02/Law-No.-151-of-2020.pdf) treats a voice as personal data,
  has applied in full [since 1 November 2026](https://www.aoshearman.com/en/insights/ao-shearman-on-data/egypt-personal-data-protection-law-grace-period-ends-and-full-compliance-is-required),
  and needs a [permit to send data abroad](https://cms.law/en/are/legal-updates/egypt-s-pdpl-executive-regulations-issued-one-year-compliance-countdown-begins).
  A saved voice print is sensitive data and needs explicit consent.
- Other places differ. [California](https://leginfo.legislature.ca.gov/faces/codes_displaySection.xhtml?lawCode=PEN&sectionNum=632) needs everyone's consent.

Wispr says that without a bot the others are [not told by default](https://docs.wisprflow.ai/articles/4497184932-notetaker-privacy-and-security-overview). Granola offers a [ready chat message](https://docs.granola.ai/help-center/consent-security-privacy/transparency-solutions/introduction.md).

## 9. Using your own AI account for notes

| | Subscription inside Ehki | Otherwise |
| --- | --- | --- |
| ChatGPT | [Officially offered](https://developers.openai.com/siwc/token-sharing-open-source) to open-source and local apps, in preview. Text only, so audio cannot leave even by mistake | API key |
| Claude | Apps [may not offer Claude.ai sign-in](https://code.claude.com/docs/en/legal-and-compliance) or route requests through a plan. Running the person's own Claude Code stays unclear for this use | API key |
| Gemini | Terms [changed about 2026-11-30](https://9to5google.com/2026/11/30/google-antigravity-terms-account-bans/) and now [allow running the unmodified tool](https://antigravity.google/terms) from another app, but not as a "raw model proxy". Google may use and read the content by default | [Paid API key](https://ai.google.dev/gemini-api/terms). The free one trains on the content |
| On the Mac | Jais 3 7B, Gemma 4 12B, Qwen3.5 9B, all Apache-2.0. No published test of Egyptian meeting notes | |

## 10. Not confirmed

- The real accuracy of any product on Egyptian and English meetings. Nobody publishes it and nothing was tried.
- Ehki's microphone level during a call, the permission check, and an hour of continuous capture on this Mac.
- Separating speakers in Arabic.
- Battery use for a meeting.
- Estarsel's Settings, an opened History item and its error messages; Wispr's complete sidebar today.
- How Egyptian courts treat recording an online call.
