# Meeting capture: public research for the design document

Checked 2027-01-01. Nothing was installed, signed up for or tested. Everything about a product is the maker's own claim unless marked otherwise. Prices are US dollars per user per month, read on 2027-01-01, unless stated.

**UNCONFIRMED** = only a secondary source, a source I could not open, or my own inference.
"Read via search" = taken from a search summary of the named page, not from the page itself.

## 0. Conclusions

1. Recording on the Mac without a bot is now the normal design: Wispr, Granola, Notion, Jamie, Krisp and every current open-source Mac app below. Bots are getting harder on all three platforms (section E).
2. In my judgement, the closest existing product to "Ehki attends meetings with me" is **Yogurt** (MIT, local, mic + system audio, names from Zoom/Teams/Meet, local summaries, dictation too). Its first-choice model for Arabic is Cohere Transcribe 2 Nano. **OpenOats 2** is close behind: simpler, no calendar, no speaker names. **Muesli** (MIT, native Swift) also combines dictation and meetings. Ehki should be measured against both before building.
3. So "local + Mac + Arabic" is not empty. What I did not find is a local product that **publishes accuracy for Egyptian mixed with English**, or is designed around it. OpenOats says in writing "dialect meetings were not measured".
4. Model choice matters more than the app around it. In Cohere's own test of Arabic-English mixed speech: Transcribe 2 (2B, open) 21.02% word errors, **Transcribe 2 Nano 42.45%**, `cohere-transcribe-03-2026` 41.75%, Qwen3-ASR-1.7B 52.10%, Whisper large-v3 72.11% (section C4). The pair is "Arabic", not Egyptian specifically. So the small model that Yogurt and OpenOats use makes about twice the errors of the 2B on this kind of speech.
5. Parakeet, the default in several apps, has no Arabic.

### Comparison

| Product | Capture | Processing | Arabic / Egyptian + English | Who said what | Notes, tasks | Calendar | Price | Licence |
|---|---|---|---|---|---|---|---|---|
| Wispr Notetaker | On device, no bot | Cloud | Arabic listed; no Egyptian or Arabic+English claim | Yes, names | Yes | Google, Outlook | Free / $15 | Closed |
| Granola | On device, no bot | Cloud | Arabic listed on desktop; "multiple languages in the same meeting" on Auto; no dialect claim | Me/Them, names with permission | Yes | Yes | Free / $14 | Closed |
| Yogurt | On Mac/Win/Linux | Local | Arabic via Cohere Nano; no Egyptian figure | Yes, names | Yes | Yes | Free | MIT |
| OpenOats 2 | On Mac | Local | Arabic via Cohere Nano; dialect not measured | Mic / System tracks | Yes, needs a notes model | No | Free | MIT |
| Meetily | On Mac/Win/Linux | Local or cloud | Whisper; open Arabic complaint | Paid edition per README | Yes | "Coming soon" | Free / $10 Pro | MIT |
| Anarlog (ex Hyprnote, Char) | On Mac (Win/Linux beta) | Local or cloud | Arabic in cloud list; built-in local model has none | Yes | Yes | Yes | Free / paid cloud | MIT app; commercial enterprise parts |
| Muesli | On Mac | Local | Several models with Arabic | Yes, system track | Yes | Not checked | Free | MIT |
| Steno | On Mac | Local | Only after switching to Whisper | Yes | Yes | Not checked | Free | MIT |
| Modwen | On Mac | Local | Built for it; no published accuracy | Yes | Yes | Not found | Free | Apache-2.0 |
| Echo | On Mac, phone | Cloud | Claims Egyptian and mid-sentence mixing | Yes | Yes | Yes | Free 30 min / AED 149.99 a year | Closed |
| Qarar | Browser tab or Mac app | Cloud | Claims Egyptian mixed with English; Egyptian accuracy "being measured" | Yes | Yes | Not found | Free 4 meetings | Closed |
| Mehwar | On Mac/Win | Cloud engines | Claims Egyptian + English | Me / other side | Yes | Not found | EGP 149 per 60 min | Closed |
| Google Meet notes | Built into Meet | Cloud | Arabic (Egypt), but one language per meeting | Not checked | Yes | Yes | In paid plans | Closed |

## A. Wispr Flow Notetaker

**What it is.** Mac, Windows, Linux, iPhone, iPad. No bot. Summaries with decisions and next steps, questions across meetings, a live "What did I miss?" recap, import from Granola and Otter, MCP access for Claude, ChatGPT and Gemini. https://wisprflow.ai/notetaker

**From meeting start to finished notes**
1. Calendar reminder 15 seconds before, or detection of any call (on by default). Automatic start is off by default; if on, a card counts down about 10 seconds. https://docs.wisprflow.ai/articles/9319084321-notetaker-settings-explained-beta
2. Reminder buttons: Join + Start, Join only, Start only, Snooze 2 minutes. Rejoining the same event continues the same note. https://docs.wisprflow.ai/articles/8955305188-meeting-detection-reminders-and-calendar-in-notetaker-beta
3. During the call: live transcript, typed "My thoughts" (left out of shares), optional pictures of shared screens. https://docs.wisprflow.ai/articles/3665250541-getting-started-with-notetaker-beta
4. Stops when the call ends (on by default). Maximum length 2 hours by default, options 30 minutes to 3 hours. (Settings page above)
5. A rough summary appears first; the full one typically takes 5 to 20 minutes. Recordings over 5 minutes are summarised automatically. https://docs.wisprflow.ai/articles/1422535682-flow-summaries-in-notetaker-beta
6. Layout: TL;DR, topics, Next Steps grouped by owner, Decisions Made. An owner is named only with evidence, and uncertain wording is kept uncertain. (Same page)

**Languages.** 21 including Arabic, detected automatically, no per-meeting choice. No dialect claim and no Arabic+English claim. https://docs.wisprflow.ai/articles/3512887047-use-notetaker-with-multiple-languages

**Speaker labels.** Names from calendar, dictionary and context; otherwise "Them" or "Speaker N"; can be renamed. https://docs.wisprflow.ai/articles/5073796184-sharing-meeting-notes-from-notetaker-beta

**Mac permissions.** Microphone plus System Audio Recording on macOS 14.4+; Screen Recording and a restart on macOS 13 to 14.3. (Getting started page)

**Audio and storage.** Uploaded audio kept 7 days (35 at most). Local audio 14 days, or 30 if unfinished. Transcripts and summaries live in Wispr's cloud with no opt-out. Training on user data is on by default for Free and Pro (opt-out), off for Growth and Enterprise. https://docs.wisprflow.ai/articles/1761520520-transcript-retention-syncing-and-deleting-meetings-in-notetaker-beta . Wispr's pages disagree in two places: the Summaries page gives 7 days for local audio, and the settings and privacy pages differ on whether screen pictures are uploaded.

**Calendar.** Google and Outlook, one account each, no iCloud. (Calendar page)

**Sharing.** Invited people get summary and transcript; anyone with the link gets the summary only; or the whole organisation. A note never shared before can default to "Anyone with the link". (Sharing page)

**MCP.** Reads notes, summaries, action items and calendar; transcripts only when asked for. No per-meeting control. https://docs.wisprflow.ai/articles/5166327995-switching-to-wispr-flow-keep-all-your-notetakers-in-one-place-mcp

**Folders and series.** Recurring series exist when meetings are linked to calendar events (read via search): https://docs.wisprflow.ai/articles/5694642921-ask-wispr-chat-with-your-meetings-and-notes-beta . A Wispr page says there are no shared folders (read via search): https://wisprflow.ai/notetaker/ai-notetaker-for-executives . I found no help page describing personal folders: **UNCONFIRMED**.

**Price.** Free with 30-day history (older notes locked, not deleted); Pro $15, or $12 paid yearly; Growth from $23 / $18; Enterprise custom. https://wisprflow.ai/pricing

**Complaints.** One hands-on review, written by a competitor, suggests 16 GB of memory and says it is not ready as a team's notetaker. **UNCONFIRMED**. https://tldv.io/blog/wispr-flow-notetaker-review/

## B. Granola

**Flow**
1. Its own pop-up 1 minute before meetings with at least 2 attendees: Join or Take notes. It also notices when an app starts using the microphone, and can be muted per app. The window then sits beside the call. https://docs.granola.ai/help-center/taking-notes/notifications.md
2. Recording starts only when you open or click a note. A floating indicator stays visible. https://docs.granola.ai/help-center/taking-notes/transcription.md
3. You type rough notes in a blank notepad. Live transcript shows Me and Them.
4. It stops when the meeting app releases the mic (after at least 3 minutes), on sleep or quit, or after 10 minutes of silence with "Are you still there?". (Same page)
5. Notes are written automatically. Your words are black, AI words grey, and a magnifying glass shows the transcript quotes behind a line. Regenerating overwrites edits. https://docs.granola.ai/help-center/taking-notes/ai-enhanced-notes.md
6. Templates: https://docs.granola.ai/help-center/taking-notes/customise-notes-with-templates.md . Chat, recipes, workflows with review before sending, MCP and API: https://docs.granola.ai/llms.txt

**Capture.** Microphone plus all system audio, not per app. macOS 13+. Needs a connection; transcription is in the cloud. Cannot transcribe uploaded files. (Transcription page)

**Permissions.** Microphone, and Screen & System Audio Recording. https://docs.granola.ai/help-center/troubleshooting/transcription-issues.md

**Audio kept?** No. It is cached for transcription and then deleted. Data is in AWS US, with no EU option; SOC 2 Type II, no ISO 27001. Anonymised data trains models by default on Basic and Business, with an opt-out. https://docs.granola.ai/help-center/consent-security-privacy/security-privacy-data-faqs.md

**Speaker labels.** Names from Meet, Zoom and Teams through the Accessibility permission, a Chrome extension for Meet, or on-device analysis of the highlighted tile. Weak with overlapping speech and shared rooms. https://docs.granola.ai/help-center/taking-notes/speaker-attribution.md

**Arabic.** One of 32 desktop languages, not on phones. "Auto" is described as covering multiple languages in the same meeting. English is labelled best quality. The app itself is English only. No dialect claim, and I found no independent Arabic test. https://docs.granola.ai/help-center/customising-granola/multi-language.md

**Consent.** See section F.

**Price.** Basic $0 with 30-day history; Business $14; Enterprise from $35. https://www.granola.ai/pricing

**Complaints**
- Granola's own list: VPN or proxy blocking, wrong device, duplicated lines on Teams for Windows, capture processes that hang until restart. (Troubleshooting page)
- Competitors and bloggers repeat three points: no audio to check against, generic speaker labels, recording that stops part-way. **UNCONFIRMED** (read via search): https://anarlog.so/blog/granola-ai-complaints/ , https://fireflies.ai/blog/granola-alternatives , https://medium.com/@trelvek/granola-review-2026-a-limitations-first-look-at-ai-meeting-notes-0bcd97d68bc4

Granola also now has dictation: https://docs.granola.ai/help-center/voice-typing/intro.md

## C. Open source and local

Stars, releases and licences read from GitHub on 2027-01-01. Licences were read from the licence file or GitHub's licence field. Almost all current Mac apps here use Core Audio process taps for system audio; some add ScreenCaptureKit.

### C1. Closest to Ehki

**Yogurt**, https://github.com/FrigadeHQ/yogurt
- MIT. 5,712 stars. v0.3.128, 2026-12-29. macOS 14.4+ on Apple silicon, Windows, Linux; 8 GB memory.
- Mic plus system audio. Detects Zoom, Teams and Meet calls and asks before recording; automatic recording is optional. Stops when the call ends.
- Cohere Transcribe 2 Nano is first choice for 14 languages including Arabic; Parakeet for 16 other European ones; Whisper for the rest. On Auto, each side can speak its own language and it follows switches.
- Names through the Accessibility permission, otherwise separates voices. Local summaries, questions with sources, local MCP server. Audio is saved by default and can be turned off.
- Open: #252 (2026-12-06), from someone using it for Gulf and Egyptian meetings mixed with English. They ask for Arabic-aware search, better Arabic defaults and right-to-left exports, and say the Arabic interface already works well. Its statement that Arabic goes through Whisper only differs from today's README. Also #433 (remember voices), #354 (two people sharing one tile are merged).

**OpenOats**, https://github.com/yazinsai/OpenOats
- MIT. 2,720 stars. v2.7.0, 2026-12-28. Swift, macOS 14.2+. Core Audio tap in `OpenOats/Sources/OatsCapture/SystemAudioCapture.swift` (path as read on 2027-01-01).
- Press Start, press Stop, get one Markdown file with notes above the transcript. Two tracks, each transcribed in one pass after Stop, echo removed, audio written to disk every couple of seconds. One kill test lost 1.1 seconds. Under 2% of one CPU core while recording (its own figures).
- Arabic uses Cohere Transcribe 2 Nano: 13.1% errors against 19.1% for Whisper, "on 80 clips of read, formal speech; dialect meetings were not measured". https://github.com/yazinsai/OpenOats/blob/main/docs/adr/0003-two-backends-with-presets.md
- Lesson from its rewrite: version 1's live copilot was "heavy, dated and fragile"; live chunks split sentences and dropped speech; only about 1 meeting in 7 got notes. https://github.com/yazinsai/OpenOats/issues/752
- Version 2 removed live transcript and calendar. Notes need a local or cloud model that you choose.
- Past problems: #444, no Arabic output because the default model was English-only; #596, system audio failing on macOS 15.7.x.

**Modwen**, https://github.com/AbdullhRtima/modwen
- Apache-2.0. 9 stars. v0.5.1, 2026-10-29. Calls itself alpha. Python, React, Swift audio helper.
- Arabic first and local. Whisper large-v3-turbo live, large-v3 for the final text. Limits detection to Arabic or English and leans towards Arabic; adds a glossary; filters known Whisper inventions; handles mixed text direction; local Qwen notes cite transcript lines.
- Claims Gulf, Levantine, Egyptian and mixed speech. Its design document calls mixed speech "Whisper's weakest point" and its ratings "my estimates, not benchmarks". https://github.com/AbdullhRtima/modwen/blob/main/docs/system-design.md

### C2. Other Mac apps

- **Meetily**, https://github.com/Zackriya-Solutions/meetily : MIT; 33,909 stars; v0.5.1, 2026-12-17; Tauri (Rust) and Next.js; Core Audio tap code in `frontend/src-tauri/src/audio/permissions.rs`. Whisper or Parakeet; summaries through Ollama or cloud. The README puts speaker identification, auto-detection and custom templates in Pro ($10 a month, paid yearly), and calendar "coming soon". Open: #427 "Arabic is not reading well in all Models" (2026-04-13), #230 speaker separation, #581 language detection per segment.
- **Anarlog**, formerly Hyprnote, then Char, https://github.com/fastrepl/anarlog : the app is MIT, but the `enterprise/` folder is under a commercial licence (https://github.com/fastrepl/anarlog/blob/main/LICENSING.md); 15,528 stars; v2.0.22, 2026-12-25; native Rust (GPUI), earlier versions Tauri; Core Audio tap in `tools/meeting-capture/Sources/CaptureCore/CallAudio.swift`; macOS 15+, Windows and Linux beta. Arabic is in its cloud list; the built-in local model (Soniqo) and live Apple Speech lists have no Arabic; Whisper files can be added by the user. Its documentation has a calendar page. https://github.com/fastrepl/anarlog/blob/main/docs/languages.mdx
- **Muesli**, https://github.com/Muesli-HQ/muesli : MIT; 1,806 stars; v0.8.9, 2027-01-01; native Swift, macOS 14.2+. Dictation and meetings together, like Ehki. Core Audio tap plus ScreenCaptureKit. Wide choice of models, including Cohere Transcribe 2, Qwen3 ASR and TinyASR. Separates speakers on the system track only. Open: #747, echo cancellation stops after a microphone gap; #638 is its list of known gaps.
- **Steno**, https://github.com/stenolabs/stenoai : MIT; 1,408 stars; v0.9.1, 2026-11-27; Electron; macOS 14.4+. Parakeet by default; Arabic needs the optional Whisper engine, which runs after Stop. Speaker separation with Sortformer or Nemotron. https://github.com/stenolabs/stenoai/blob/main/docs/features/transcription.mdx
- **Minutes**, https://github.com/silverstein/minutes : MIT; 1,666 stars; v0.46.0, 2026-12-21; Rust and Tauri; Core Audio tap plus ScreenCaptureKit; Whisper; Markdown files and MCP. Open complaints on speaker separation (#1149), Whisper inventing text (#1417), silent Bluetooth mic (#1057).
- **EnviousWispr**, https://github.com/saurabhav88/EnviousWispr : GPL-3.0; 292 stars; v2.6.5, 2026-12-27. Dictation with meetings in beta. GPL code cannot be copied into an app under a permissive licence.
- **Transcripted**, https://github.com/r3dbars/transcripted : MIT; 124 stars; v1.1.90, 2026-12-31; macOS 26+. **Purr**, https://github.com/iamarunbrahma/purr : MIT; 117 stars; v0.0.2, 2026-11-03.

### C3. Servers, bots and not open source

- **Scriberr**, https://github.com/rishikanthc/Scriberr : MIT; 3,192 stars; last release v1.2.0, 2025-12-17. Go server you host yourself, for uploaded files; does not capture Mac calls. Whisper, Parakeet or Canary, with speaker separation. Code was still being pushed on 2026-12-30.
- **Vexa**, https://github.com/Vexa-ai/vexa : Apache-2.0; 3,134 stars; v0.12.28, 2026-10-09, and v1.0.0-rc.1, 2026-12-26. Bot for Meet and Teams; its README says Zoom audio and transcript are not yet shown to work in this release. Self-hosted in Docker. Open: Meet bots stuck in the lobby (#1110, #1118).
- **Attendee**, https://github.com/attendee-labs/attendee : Elastic License 2.0, so source-available, **not open source**; 863 stars; v1.119.0, 2026-12-30. Python and Django. The licence forbids offering it to others as a hosted service. Open: Zoom web join failure (#919).
- **screenpipe**, https://github.com/screenpipe/screenpipe : its own commercial licence, **not open source** (earlier versions were MIT); 22,933 stars; app v2.7.230, 2026-12-31. Rust. Personal non-commercial use is free. Open: one person split into very many speakers (#8063), Parakeet repeating itself (#8060). Arabic bug #451 was closed in 2024.
- **Recall.ai Desktop SDK**: an npm package that needs a backend and API key. I found no public source. https://docs.recall.ai/docs/desktop-sdk

### C4. Reusable parts and model evidence

- **FluidAudio**, https://github.com/FluidInference/FluidAudio : Apache-2.0; 3,506 stars; Swift and Core ML. Transcription, speech detection and speaker separation; runs Cohere Transcribe 2. OpenOats uses it. Open speaker-separation bugs: #1204, #1304.
- **Cohere Transcribe 2** (2B) and **Nano** (450M), 2026-12-07, Apache-2.0, 14 languages including Arabic, word timestamps. https://cohere.com/blog/transcribe-2
  - Arabic-English mixed speech (SwitchLingua, all runs by Cohere), word errors: Transcribe 2 21.02%, Whisper large-v3 72.11%, Qwen3-ASR-1.7B 52.10%, `cohere-transcribe-03-2026` 41.75%, **Nano 42.45%**; cloud: MAI-Transcribe-2.5 10.93%, ElevenLabs Scribe v3 14.95%, OpenAI gpt-transcribe 19.50%. https://arxiv.org/html/2612.19230 (Table 16)
  - Nano makes more than twice as many errors as the 2B on mixed speech, averaged over 8 pairs (14.91% against 7.05%), and about twice as many on Arabic-English (42.45% against 21.02%). Cohere says to use the 2B if speech switches often. No live streaming. Automatic language detection helps on Arabic-English clips of 4 seconds or longer and hurts on shorter ones. https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano
  - Arabic leaderboard, which includes dialects: 2B 19.96%, Nano 22.29%. Same paper, Table 15.
  - My inference: Yogurt and OpenOats ship the model its maker advises against for frequent switching.
- **Cohere Transcribe Arabic** (2B, July 2026, Apache-2.0), Cohere's internal tests: Egyptian 19.16%, Arabic-English mixed 27.84%; Whisper large-v3 28.25% and 36.90%. Its model card still reports "inconsistent performance on code-switched audio". https://huggingface.co/blog/CohereLabs/cohere-transcribe-arabic-07-2026-release , https://huggingface.co/CohereLabs/cohere-transcribe-arabic-07-2026
- **Egyptian-English specifically**: Perle AI preprint, May 2026, 300 deliberately hard clips per pair, cloud engines only: ElevenLabs Scribe v2 13.1%, gpt-4o-transcribe 45.9%, Azure 54.6%, Google Chirp 3 59.7%. Part of the error is only spelling English words in Arabic letters. https://arxiv.org/pdf/2605.19069 . The public test set could measure Ehki: https://huggingface.co/datasets/Perle-ai/ASR_Code_Switch (check its terms first)
- Figures from different test sets cannot be compared with each other.

## D. Other products

### D1. International

| Product | Capture | Arabic | Who said what | Notes and tasks | Calendar | Price (monthly / yearly rate) | Source |
|---|---|---|---|---|---|---|---|
| Otter | Bot; desktop app without one (**UNCONFIRMED**) | Listed among 25 | not checked | not checked | not checked | Free 300 min; $16.99 / $8.33; $30 / $19.99 | https://otter.ai/pricing |
| Fireflies | Bot, extension or desktop app | 100+ languages; multi-language mode from Business | not checked | not checked | not checked | Free; $18 / $10; $29 / $19; $39 | https://fireflies.ai/pricing |
| Fathom | Bot; without one in Mac beta | Pages conflict: 38 languages or 7; Arabic in a Mac-app list (read via search), **UNCONFIRMED** | not checked | Yes (https://www.fathom.ai/features) | not checked | Free; $20 / $16; $19 / $15 team; $34 / $25 | https://www.fathom.ai/pricing , https://help.fathom.video/en/articles/11577345 |
| tl;dv | Bot | 100+ languages | not checked | AI notes yes; tasks not checked | not checked | Free; $18, $29 yearly rate | https://tldv.io/app/pricing/ |
| Read AI | Bot and desktop apps | Listed | Yes | Yes | Google Calendar | Free 5 a month; $19.75 / $15; $29.75 / $22.50 | https://www.read.ai/plans-pricing |
| Krisp | No bot; bot optional | Not found for notes; only for its separate voice translation (read via search), **UNCONFIRMED** | Yes | Yes | Yes (https://krisp.ai/ai-note-taker/) | $8, $15 yearly rate | https://krisp.ai/pricing/ |
| Jamie | No bot | 60+ languages; Arabic not checked | Yes | Yes | not checked | Free 10 notes; $29 / $24; $55 / $46 | https://www.meetjamie.ai/pricing |
| Notion | No bot, desktop | Listed among 23; mixed speech not addressed | Yes | Notes yes; tasks not checked | Yes | Business or Enterprise plan | https://www.notion.com/help/ai-meeting-notes |
| Zoom AI Companion, My Notes | Built in; My Notes also covers other apps | Arabic; Egypt variant for some features | not checked | Notes yes; tasks not checked | not checked | In paid plans from $14.16; standalone from $8.33 (read via search) | https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0078144 , https://library.zoom.com/ai/ai-whitepaper/my-notes |
| Google Meet "Take notes for me" | Built in | **Arabic (Egypt)** since 2026-12-08, but **one spoken language per meeting** | not checked | Yes | Yes | In eligible Workspace and Google AI plans | https://workspaceupdates.googleblog.com/2026/12/take-notes-for-me-and-meeting-transcripts-in-Google-Meet-expand-to-25-languages.html |
| Teams recap | Built in | Arabic; caption list shows Saudi and UAE, not Egypt | not checked | not checked | not checked | Teams Premium $10 yearly rate | https://support.microsoft.com/en-us/teams/meetings/recap-in-microsoft-teams , https://www.microsoft.com/en-us/microsoft-teams/premium |
| ChatGPT Record | On Mac, no bot, 2-hour limit | "Works best in English" | Yes, can be renamed | Yes, on request | not checked | Plus and above | https://help.openai.com/en/articles/11487532-chatgpt-record |
| Apple Notes, call recording | On device | Arabic not in the Notes transcription list | not checked | not checked | not checked | Free | https://support.apple.com/guide/iphone/record-and-transcribe-audio-iphbe11247b5/ios |

"Not checked" means I did not confirm it, not that it is missing.

All are closed source and process in the cloud, except Apple. Krisp has described on-device transcription for English only (older page, **UNCONFIRMED**). Apple Voice Memos was not checked. Record exists only in "ChatGPT Classic", but OpenAI's page says the new desktop app takes meeting notes too, through a Meetings plugin; I did not look into that feature. A claim that Classic retires in January 2027 is a forum post, **UNCONFIRMED**. For the 100+ and 60+ language products I did not confirm Arabic by name. No product in this table claims Egyptian mixed with English.

### D2. Arabic-first

All are closed. None states that transcription runs locally. Dialect claims are the vendors' own.

- **Echo** (CNTXT), https://www.meetwithecho.ai/ : Mac menu bar, mic plus system audio, no bot; phones. Claims Egyptian and mixing within a sentence. Also dictation. Free 30 minutes a month; Pro AED 149.99 a year. Audio goes to the Munsit service; text goes to OpenAI for summaries. https://www.meetwithecho.ai/privacy
- **Qarar**, https://getqarar.com/en/ : no bot; browser tab, or a Mac menu-bar app on macOS 14.4+. Keeps Egyptian words as spoken and English in Latin letters, writes notes in formal Arabic, links each note to its line, leaves unknown speakers unnamed, and writes "Not stated" for a missing owner. Cloud, stored in North America, audio deleted after 30 days. Free: 4 meetings of 90 minutes. Says 4.6% errors on 2 hours of one Levantine speaker; Egyptian is "being measured".
- **Mehwar** (Nabriq), https://nabriqapp.com/ : Mac and Windows, mic plus system audio, no bot, "me / other side". Claims Egyptian and English mixed. EGP 149 for 60 minutes, 750 for 300, 2,000 for 1,000; EGP 2,950 lifetime with your own key.
- **Hibr**, https://hibr.tech/ : Mac, no bot, notepad like Granola. Claims Arabic-English mixing; names no dialect. Price and processing place not stated.
- **Konvo**, https://konvoz.app/ar/ai-note-taker : Mac, Windows, Linux, no bot; $4 / $9. Admits that frequent switching inside a sentence may be missed.
- **Munsit**, https://www.munsit.com/notetaker : bot for Meet and Teams, or browser tab. Claims 25+ dialects including Egyptian.
- **Taqriry**, https://www.taqriry.ai/ : bot; Egyptian; calendar; $15 / $25.
- **Maglis**, https://www.maglis.ai/ : bot that announces itself in chat; Egyptian; $6.99 / $19 / $39.
- **MeetriX** (Lisan), https://meetrix.lisan.com/faq/ : bot; claims 32 dialects and 1.62% character errors in its own test.
- **Khulasa**, https://khulasa.ai/ar/benchmark : bot; on-premises option. Its own test gives 35.14% word errors overall and 29.08% on English words. **Egyptian is not covered.**
- **Nabrah**, https://notetaker.nabrah.ai/en/pricing : bot, Saudi, SAR 96. **Notah**, https://www.notah.ai/ : SAR 0 / 60 / 85 / 110.
- Phone only, in person: **Mahdar** (Egyptian + English, cloud, $6.99 a month or $49.99 a year) https://apps.apple.com/us/app/mahdar-meeting-notes-tasks/id6818769548 ; **Mudawin** ($12.99) https://mudawinapp.com/ ; **PithyAI** https://meetpithyai.com/ar/about/

## E. What a joining bot takes

**Zoom**
- Since 2026-03-02, apps built on the Meeting SDK that join outside meetings need a token tied to a user (OBF or ZAK), or must use RTMS. With OBF, that user must already be in the meeting, and the app is removed when they leave. https://developers.zoom.us/blog/transition-to-obf-token-meetingsdk-apps/ , https://devforum.zoom.us/t/updates-to-meeting-sdk-authorization-faq/139269
- Current documentation says the Meeting SDK "does not support bots or AI notetakers" and points to RTMS. https://developers.zoom.us/docs/meeting-sdk/
- Public apps need Marketplace review. RTMS is paid; a forum post gives about EUR 0.0092 a minute for the stream. **UNCONFIRMED**. https://devforum.zoom.us/t/rtms-self-service-purchasing-is-now-available/144524

**Google Meet**
- The Meet Media API never left Developer Preview. Google announced on 2026-10-28 that it is being wound down; **it stops on 2027-01-15**. https://developers.google.com/workspace/meet/release-notes?hl=en
- That leaves bots driving a browser, which a host must admit. Meet reportedly flags suspicious ones. **UNCONFIRMED**. https://www.uctoday.com/security-compliance-risk/google-meet-launches-update-to-better-screen-suspicious-bots/

**Microsoft Teams**
- A bot that receives raw audio must be C#/.NET on Windows Server in Azure with a public address. https://learn.microsoft.com/en-us/microsoftteams/platform/bots/calls-and-meetings/requirements-considerations-application-hosted-media-bots
- Teams detects outside bots. The default is to require approval, and admins can block them. https://learn.microsoft.com/en-us/microsoftteams/manage-external-bots

**Buying it**

| Service | Price | Source |
|---|---|---|
| Recall.ai | $0.50 an hour + $0.15 transcription; 5 hours free | https://www.recall.ai/pricing |
| Attendee | $0.50 falling to $0.35 an hour; 5 hours free | https://attendee.dev/pricing |
| Vexa | $0.30 an hour + $0.20 transcription, or $12 a seat; self-hosted $0 | https://vexa.ai/pricing |

**Without a server?** I found no official route for outside meetings on any of the three. Vexa runs in Docker on a Mac for trying out; it recommends Linux for real use. It would still join as a visible guest and need admission. Conclusion (my inference): a bot does not fit an on-device app.

## F. Telling people

**How products do it**

| Method | Who |
|---|---|
| Chat message sent once, after transcription starts and someone else has joined | Granola: https://docs.granola.ai/help-center/consent-security-privacy/transparency-solutions/introduction.md ; Maglis bot |
| "Transcribing" watermark on the user's own video | Granola (macOS 14+, same page) |
| Note in the calendar invitation | Wispr, off by default, Google Calendar, organiser only: https://docs.wisprflow.ai/articles/4497184932-notetaker-privacy-and-security-overview |
| Spoken consent message | Notion; plays through the computer's speakers, not the call microphone (read via search): https://www.notion.com/help/ai-meeting-notes |
| Consent email | Jamie |
| User confirms consent before use | Qarar before each upload; Notion by pressing Start; OpenOats once |
| Visible participant | Any bot |

Granola and Wispr both say the user is responsible. Wispr says that without a bot, participants are **not** told by default. Granola's advice: https://docs.granola.ai/help-center/consent-security-privacy/getting-consent.md

**Law. This is not legal advice; an Egyptian lawyer should confirm it.**

*Egypt, Penal Code Article 309 bis.* Up to one year's detention for listening to, recording or transmitting by a device private talk in a private place or by telephone, without consent or legal permission. If it is done during a meeting within sight or hearing of those present, their consent is presumed. Equipment is confiscated and recordings erased. https://sherloc.unodc.org/cld/en/legislation/egy/criminal_code/book_two_-_part_7/article_309_bis/article_309_bis.html ; Arabic: https://masaar.net/ar/egypt_laws/%D8%A7%D9%84%D9%85%D8%A7%D8%AF%D8%A9-309-%D9%85%D9%83%D8%B1%D8%B1/
- Article 309 bis (a) separately punishes publishing or using such a recording. I read this on the Egyptian Bar Association site, not in an official text, so **UNCONFIRMED**. https://egyls.com/%D8%AD%D9%85%D8%A7%D9%8A%D8%A9-%D8%AD%D8%B1%D9%85%D8%A9-%D8%A7%D9%84%D8%AD%D9%8A%D8%A7%D8%A9-%D8%A7%D9%84%D8%AE%D8%A7%D8%B5%D8%A9-%D8%A8%D9%8A%D9%86-%D8%A7%D9%84%D9%88%D8%A7%D9%82%D8%B9-%D9%88%D8%A7/
- The same site (2021) says consent can be implied when a speaker knows about the recording and carries on. https://egyls.com/%D8%AA%D8%B3%D8%AC%D9%8A%D9%84-%D8%A7%D9%84%D8%A3%D8%AD%D8%A7%D8%AF%D9%8A%D8%AB-%D8%A7%D9%84%D8%B4%D8%AE%D8%B5%D9%8A%D8%A9-%D9%81%D9%8A-%D8%A7%D9%84%D9%82%D8%A7%D9%86%D9%88%D9%86/
- An Egyptian law firm (August 2026) says that being a party to the call does not by itself make recording lawful. https://asaslegalfirm.com/OurBlogs/%D8%B9%D9%82%D9%88%D8%A8%D8%A9-%D8%AA%D8%B3%D8%AC%D9%8A%D9%84-%D8%A7%D9%84%D9%85%D9%83%D8%A7%D9%84%D9%85%D8%A7%D8%AA-%D8%A8%D8%AF%D9%88%D9%86-%D8%A5%D8%B0%D9%86-%D9%81%D9%8A-%D8%A7%D9%84%D9%82%D8%A7%D9%86%D9%88%D9%86-%D8%A7%D9%84%D9%85%D8%B5%D8%B1%D9%8A-2026?id=125
- Whether an online call counts as a "meeting", and whether silent recording on a Mac gets the presumed consent, is **UNCONFIRMED**. The presumption rests on people being able to see or hear it happen, so telling them openly is the safer design.

*Egypt, Data Protection Law 151 of 2020.* A voice is personal data, and processing needs consent or another legal basis (Articles 2 and 6). Data that people hold for others and process only for personal use is outside it (Article 3 of the issuing law); whether work meetings qualify is **UNCONFIRMED**. https://eg.andersen.com/wp-content/uploads/2026/02/Law-No.-151-of-2020.pdf
- Full compliance required since 1 November 2026. https://www.aoshearman.com/en/insights/ao-shearman-on-data/egypt-personal-data-protection-law-grace-period-ends-and-full-compliance-is-required
- Sending data abroad needs a permit. https://cms.law/en/are/legal-updates/egypt-s-pdpl-executive-regulations-issued-one-year-compliance-countdown-begins . Keeping everything on the Mac avoids that transfer (my inference).
- Fines EGP 200,000 to 5 million. https://www.clydeco.com/en/insights/2026/01/egypt-regulatory-update-on-data-privacy

*Elsewhere.* Rules differ. California, for example, requires the consent of **all** parties to record a confidential conversation. https://leginfo.legislature.ca.gov/faces/codes_displaySection.xhtml?lawCode=PEN&sectionNum=632

## G. Flow worth borrowing (my recommendation)

1. **Start:** calendar reminder or "an app is using the microphone", then one click. Never record silently. (Granola, Wispr, Yogurt)
2. **Tell people:** offer a ready chat message at that moment. (Granola)
3. **During:** small visible indicator and a notepad. Save two tracks to disk continuously. No live transcript in the first version. (OpenOats 2)
4. **Stop:** when the call ends, with a question after long silence. (Granola)
5. **After:** transcribe each track in one pass, separate speakers on the system track only, then write notes. (OpenOats 2, Muesli)
6. **Notes:** summary, decisions, next steps by owner; an owner only when someone said so. The user's words look different from the AI's, and every line opens its transcript quote. (Wispr, Granola, Qarar)
7. **Language:** transcript as spoken with English in Latin letters; notes in the language the user picks. (Qarar)
8. **Result:** one Markdown file on the Mac.

## H. Gaps

- No local product found with published accuracy for Egyptian mixed with English in meetings.
- No local product found that says it runs Cohere's 2B model by default for mixed Arabic-English meetings. I did not check every app's model menu; Muesli offers Cohere Transcribe 2.
- The Arabic-first Mac apps that claim Egyptian + English (Echo, Qarar, Mehwar) use cloud services.
- Google supports Egyptian Arabic but only one language per meeting.
- Arabic search that ignores spelling variants, and right-to-left exports with English inside, are still an open request in Yogurt.

## I. Not confirmed

- Real accuracy of any product on Egyptian + English meetings. Nothing was tested.
- Wispr personal folders; Arabic in Krisp, Fathom and Jamie; Apple Voice Memos.
- Whether Hibr processes locally or in the cloud.
- Independent, non-competitor complaints about Granola and Wispr Notetaker.
- How Egyptian courts treat recording an online call.
