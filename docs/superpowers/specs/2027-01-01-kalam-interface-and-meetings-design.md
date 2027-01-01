# Ehki design: the window, and meetings

Date: 2027-01-01. **Status: approved by Obada on 2027-01-01, with all five decisions and the changes to phase 1 listed at the end.**

Evidence and links: `docs/research/2027-01-01-alternatives.md`. Mockup: `docs/mockups/2027-01-01-kalam-window.html`.
It builds on the approved phase 1 design and does not edit it. Changes it asks of that design are listed at the end.

## Intent

Obada's words: "I want an interface like Wispr Flow and Estarsel. I want it to attend meetings with me."

1. **A window.** Today Ehki is a menu, a pill and a settings box. What was said disappears after the next dictation. The window gives a
   place to find it, fix it, and teach Ehki words.
2. **Meetings.** Ehki listens while Obada is in a meeting, and afterwards gives a transcript, a summary, decisions and tasks.

**Goals**
- Find anything dictated, and fix a wrong word in two clicks so it stays fixed.
- After a meeting: what was decided, who does what, and the exact words behind each point.
- Audio never leaves the Mac. Text leaves only to an AI account the person turned on.
- The same in Arabic right-to-left and English.

**Not goals:** a bot that joins calls, video or screen recording, reading the screen, team sharing, syncing, streaks, accounts of our own.

**Would make it a failure**
- Notes state a decision, a date or a task owner that nobody said.
- A meeting looks recorded and is silent or cut short.
- Recording starts without the person choosing it.
- Meetings make dictation slower or less reliable.

## Assumptions made while Obada was away

| Assumption | If wrong |
| --- | --- |
| "Attend meetings with me" means Ehki listens on the Mac while Obada is there, and no bot joins | A bot needs a server and sends audio away. Compared in the research, section 4. It is a different product |
| Calls are mostly Zoom, Meet, Teams or Slack, in Egyptian with English | The design does not depend on the app |
| Obada is usually alone at the Mac, so the microphone is "me" | A room with several people needs voices separated on that track too (phase 5) |
| Notes matter more than live text during the call | Live text is phase 6 |
| The phase 1 path (microphone, key, inserting text) works once permissions are given | It has not been tried. Phase 2 is not called done before it is |

## Approaches

### Build, adopt or help

| | Good | Bad |
| --- | --- | --- |
| **A. Grow Ehki, reuse MIT code for capture (recommended)** | One small app, Arabic interface, the word list and choice of listener already built, our rules on honesty. The hard part, capture, has MIT code to start from | We carry the work and the upkeep |
| B. Fork Muesli | Has almost everything today: dictation, meetings, ChatGPT sign-in, several listeners | About 17 MB of Swift, including screen history and computer control. No interface translations found. Same reason LocalScribe was not forked |
| C. Ehki for dictation, Yogurt for meetings | Meetings now, free, with an Arabic interface | Two apps, two word lists. Its Arabic listener is the small Cohere model, which makes about twice the errors of the large one on mixed speech |
| D. Improve Arabic inside Yogurt | Helps the most people | Its owners decide, and it is a web-based app |

**A holds only if Ehki can hear Egyptian and English meetings clearly better than Cohere Nano, the listener Yogurt already ships.** That is
measured before meetings are built (check 2 below). If it fails, C is the honest answer for meetings and the window still stands by itself.

### How to hear the meeting

1. **Two tracks on the Mac (recommended).** Your microphone, and everything the Mac plays. You are told apart from the others with no
   model. One new permission, for system audio.
2. Microphone only. No new permission, but with headphones the others are not heard at all.
3. A bot. See the assumptions.

### When to write it down

1. **After the meeting (recommended).** Each track is transcribed in one pass. Better text, no load during the call, works with any
   listener. An hour of synthetic speech took TinyASR 36 seconds here and would take QwenCleo about 2.5 minutes. A real meeting has two
   tracks and steps around them, so expect longer. Phase 3 measures it.
2. Live. Useful for "what did I miss", but it splits sentences and drops speech. OpenOats shipped it and removed it. Later, as a preview only.

## The window

```
┌───────────────┬──────────────────────────────────────────┐
│ Home          │                                          │
│ Meetings      │   the chosen page                        │
│ History       │                                          │
│ Words         │                                          │
│               │                                          │
│ Write as      │                                          │
│ [Spoken|Engl.]│   appears when phase 4 ships             │
│ Settings      │                                          │
└───────────────┴──────────────────────────────────────────┘
```

Mirrored in Arabic. The sidebar shrinks to icons in a narrow window. Ehki stays a menu bar app: the window opens from the menu, and the
Dock icon shows only while it is open. Closing the window never stops dictation or a meeting.

| Page | Shows | Actions |
| --- | --- | --- |
| **Home** | Anything that needs fixing, first. Then the key, the microphone with a Test button, and the listener. Then today's dictations. One plain count: words this week | Change any of the three; start a meeting; open a dictation |
| **Meetings** | Meetings by day: title, length, state (recording, writing, ready, needs attention) | Start, open, search, delete |
| **History** | Dictations by day, with search that ignores أ/إ/آ, ة/ه, ى/ي and diacritics | Copy, fix a word, see what was heard before cleanup, delete |
| **Words** | Your words with their "heard as" spellings, and word packs with a switch each | Add, edit, switch a pack, export and import |
| **Settings** | One page with sections: Dictation, Listeners, Meetings, AI accounts (phase 4), Privacy and storage, About | |

**Fix a word.** Open a dictation or a transcript line, click the wrong word, type the right one. Ehki corrects that text and offers to
add the heard spelling to Words. It warns when the heard word is also an ordinary Arabic word. There is no "when it fits" choice: with
rules only, Ehki cannot judge that. It can come with phase 4, where a language model reads the sentence.

**History keeps text, not sound.** Each item holds the text that was written, the text as heard, the time, the app's name and the
listener. Dictation audio is still never written to disk. So there is no playback. To make Undo and Retry possible, the audio of the last dictation
stays in memory until the next one starts, or for 5 minutes. After Esc the pill offers Undo for 5 seconds. History can be kept forever (default), 30 days, or off.

**First run** keeps today's setup and adds a level that moves with the voice, next to the microphone's name. The microphone is on only
while that page or Test is open. It does not mention meetings.
Their setup appears the first time Meetings is opened.

**Look.** Native controls, system fonts, its own colours. One idea runs through everything: two voices, two colours. Yours is amber, the
others' is blue, in the pill, the live page, the transcript and the sources. Colour is never the only sign: each also has a name.

## A meeting, from start to notes

**First time only.** A page explains the two tracks and asks for system audio. The macOS question is asked here and never at the start of a
meeting, because one left unanswered for about a minute can break audio in the whole app until it restarts. If that happens, Ehki offers to
restart. Then it plays a short sound to prove it is heard (from a
separate helper, because Ehki leaves its own sound out), shows how long audio is
kept, and says that recording people may need their agreement.

**1. Start.** From Home, Meetings or the menu. Never by itself. A small sheet has the title, the microphone, whether headphones are on,
and a ready message with a Copy button:

> هسجل الاجتماع على جهازي عشان برنامج يكتبلي ملخص. التسجيل مش هيخرج من الجهاز وهيتمسح بعد 7 أيام. حد عنده مانع؟
> I'd like to record this meeting on my Mac so an app can write my notes. The recording stays on my Mac and is deleted after 7 days. Does anyone mind?

The days follow the setting. If notes go to an online account, the message adds that the text will be processed by it. Ehki cannot send the message or know the answer,
so it reminds and does not block.

**2. During.** The pill becomes a meeting pill: a red dot, the time, a level for you and one for the others, Pause and Stop. It can be
dragged and does not take focus. The page beside it is a notepad: what you type is kept with its time. A line says that muting in the
call app does not mute Ehki.

- Both tracks are written to disk every second or so, so a crash loses little.
- If the other side's track holds nothing at all for 45 seconds while another app is playing sound, the pill says so, and Ehki rebuilds that
  track. This covers a refused permission and a track that died. A call app that is open and silent can look the same, so the wording is
  "Cannot hear the others", not "broken".
- A quiet microphone is harder to tell from a person who is listening. The pill always shows both levels, and Ehki warns when yours stays far
  below what it was at the start. How well this works is unproven; check 1 gives the first numbers.
- Dictation still works during a meeting. Those seconds are replaced with silence in the meeting's microphone track, so dictation is
  neither saved nor in the transcript.
- Closing the lid stops the recording. On wake Ehki marks the gap and asks whether to continue.

**3. Stop.** By you. After 10 minutes with no voice, or when the call app leaves the microphone (phase 5), Ehki asks. If nobody answers
within 5 minutes it stops and keeps everything.

**4. Writing.** In the background, with progress. Quitting resumes it next time.

```
two tracks -> level check -> echo removed if on speakers -> cut into pieces at pauses
  -> chosen listener -> word list -> lines with a number, a time and a speaker -> transcript
  -> notes, if a notes writer is on -> checks -> notes
```

**5. The result.** Two tabs.
- **Notes:** summary, decisions, tasks, open questions, and your own notes in their own style. Every AI point carries a time that opens the
  line behind it, and plays it while the audio is kept.
- **Transcript:** lines by speaker. Rename a speaker once and it changes everywhere. Fix a word here too.

Copy or export as Markdown. Write the notes again with another model or in another language; your edits are never overwritten without
asking.

### What makes the notes honest

In our test a local model quoted every line correctly and still invented two dates and an owner. So quotes are necessary and not enough.

Points are collected first, **in the words of the transcript**. The checks run on those. Only then are the notes written, in the chosen
language, from the points that passed. So "Tuesday" in English notes is checked as "التلات".

| Rule | Enforced by |
| --- | --- |
| Every point names its line and copies words from it. If the words are not in that line, the point is dropped | Code |
| A date or a number must be among the copied words. Otherwise it is left blank | Code |
| A decision needs a second line where someone agrees. Otherwise it is listed as "discussed" | Code checks that the line exists; whether it is agreement is the model's judgement |
| A task's owner is always a **suggestion** until you accept it, with one click. Code cannot know who really took a task, and echo can put someone else's "I will" in your track | You |
| Each sentence of the summary names the points it came from, and may not contain a number or date they do not | Code. Its wording is still the model's |
| Questions inside the transcript are never answered | Instructions, and tests |
| No notes writer, or it failed: the transcript is complete by itself and says so | Code |

This lowers the risk and does not remove it. The notes page says that a model wrote it, and every source is one click away.

A long meeting is read in parts: points are collected from each part, then joined.

## What stays and what leaves

| | Where |
| --- | --- |
| Dictation audio | Memory only, then gone |
| Meeting audio | This Mac. Never sent, by any setting |
| Transcripts, notes, history, words | This Mac |
| Text for translation | To the account chosen for translation, only the sentence dictated. Off until chosen |
| Text for notes | To the account chosen for notes, which can be a different one. Off until chosen. The page shows which wrote it |
| With a model on the Mac | Nothing leaves |
| Network otherwise | Downloading models. No analytics |

**Storage.** In `~/Library/Application Support/Ehki/`. History and meetings are encrypted with a key kept in the Keychain. Your words stay in
one readable file, as now. Meeting audio is left out of Time Machine
backups. Without the key the files cannot be read, so Export is the way to keep a copy. Exported Markdown is not encrypted.

**Meeting audio** is about 230 MB an hour while recording and is compressed after the transcript is ready. It is deleted **7 days** after that. The choices are: as soon as the
transcript is ready, 7 days, 30 days, or keep. If writing failed, it stays until it succeeds or the person deletes it.

**Deleting** a meeting removes audio, transcript and notes together, after one confirmation that says so. "Delete audio only" is separate.
Settings has "Delete all meetings" and "Delete all history". What was already sent to an AI account follows that service's rules, and
the confirmation says that when it applies.

**Voices** are "Speaker 1, 2, 3" and mean nothing outside that meeting. Ehki does not remember anyone's voice. That would be a separate
choice for each person, later, if wanted.

## Telling the other people

- Ehki never starts by itself, and while it records there is always a visible pill and the macOS recording dot.
- The start sheet offers the ready message every time. This can be turned off in Settings.
- In Egypt, recording private talk without consent is a crime, and presumed consent rests on people being able to see or hear it happen.
  A silent recording on a Mac may not qualify. This is not legal advice. Telling people is the safe design.
- A company may have its own rule about recording its meetings. Worth checking before the first work meeting.

## How it fits the current code

| Today | Becomes |
| --- | --- |
| `SpeechEngine`, `TinyASREngine`, `QwenCleoEngine`, `LlamaServer`, `ModelStore` | Reused as they are. Ehki cuts the pieces, so a listener needs no word times |
| `WordList`, `Cleanup` | Reused for transcript lines. Arabic search uses the same letter rules |
| `DictationSession` | Small changes: it also hands over the text as heard, and keeps the last audio in memory for Undo and Retry |
| `PillController`, `PillView` | One panel, three contents: dictation, meeting, both |
| `SettingsView`, `SetupView`, `ListenerCards`, `MenuContent` | Their contents move into the window's pages; the separate Settings window goes away |
| `MicrophoneRecorder` | Stays for dictation, and can keep what a cancelled dictation recorded. It keeps everything in memory and drops the times, which a meeting cannot do |

New parts, each testable without the app:

| Part | Does |
| --- | --- |
| `Library` | Saves, finds and deletes dictations and meetings; encryption; deletion on time |
| `MeetingRecorder` | Two tracks on one clock, written as they arrive; levels, gaps, rebuilding after a device change |
| `SystemAudioTap` | The other side. Starts from Anarlog's `tools/meeting-capture` (MIT), with auto-start off and Chromium's permission check |
| `MeetingWriter` | Tracks to numbered lines; resumes after a crash |
| `TextService` | One connection to an AI account, used by both translation and notes. Replaces the planned `Translator` |
| `NotesWriter` | Collects points, applies the rules above, writes the notes |

**Dictation comes first.** Writing a meeting pauses between pieces whenever you dictate. If the listener you dictate with is loaded, it answers.
If another large model holds the memory, TinyASR answers and the pill says so, as it does today. Macs with 32 GB or more may keep both loaded.
Nothing heavy runs while a meeting is being recorded, so dictating then is as fast as now.

**AI accounts in phase 4**

| | Translation | Meeting notes |
| --- | --- | --- |
| ChatGPT | Your account, or an API key | Same |
| Claude | API key, or your own Claude Code with the known doubt about its rules | Same |
| Gemini | API key, or your own `agy` with the known doubt | **Paid API key only.** By default Google may use and read what goes through `agy`, and the free key trains on it |
| On the Mac | Jais, as already decided | A model chosen by test: Gemma 4 12B, Qwen3.5 9B and Jais. Jais took a minute for 14 lines, far too slow for an hour. Notes on the Mac ship when one passes the phase 4 tests and writes up an hour in under 10 minutes on a 32 GB Mac. Phase 4 does not wait for it |

**New permissions**

| | When asked | Needed for |
| --- | --- | --- |
| System audio recording | First time Meetings is opened | Hearing the others |
| Calendar, full access | Only if turned on, phase 5. macOS has no read-only choice | Titles and reminders |

## Two checks before meetings are built

They are cheap and can change the plan.

**Check 1: capture.** A small separate test tool, not Ehki. First an hour of a public recording played on the Mac, with nobody on the line, to
see that both tracks survive. Then **one real call of about 15 minutes**, with Obada's yes, between Obada and someone who agreed, or Obada's
own second device. Everything recorded is then deleted.

| Question | Good enough | If not |
| --- | --- | --- |
| Is the microphone usable while Zoom and Meet hold it, on speakers and on headphones? | After adding gain, the listener gets at least 9 of 10 words it gets from the same sentences with no call | Try the headset's own microphone. Then Apple's voice processing, accepted only if the person on the other end hears no difference and the call is not noticeably quieter |
| Is the other side heard, and the permission understood? | Yes in Zoom and in Meet | Try the older ScreenCaptureKit route, which asks for screen permission |
| How much echo on speakers? | The others' words rarely appear as yours after removal | Meetings ask for headphones |

If no microphone route works, meetings stop here and Obada is told.

**Check 2: which listener.** TinyASR (updated), QwenCleo and Cohere Transcribe 2 (2B), against Cohere Nano as the one to beat, on public
Egyptian-English recordings. Nothing new is recorded.
- 100 conversational lines, 100 hard lines, a silence set, and one joined hour.
- Each line is marked "meaning kept" or "meaning lost" against the published text, without knowing which listener wrote it. The builder marks
  them all. Obada marks 20 mixed lines, about 10 minutes, to confirm the marking is fair.
- Also recorded: English words in English letters, time and memory.
- **Pass:** at least 85 of the 100 conversational lines keep their meaning, nothing invented in silence once a voice check runs first, no
  speech lost in the hour, and clearly fewer lost lines than Nano.
- The best that passes becomes the meeting listener. It can differ from the dictation one.
- None passes: meetings wait, and option C is offered.

## Phases

Ordered so the useful and certain comes first, and the two largest unknowns are answered before meetings are built. Some things stay unproven
until phase 3 itself: headsets connecting in the middle of a call, recovery after a track dies, and battery use.

| Phase | Obada gets | Depends on |
| --- | --- | --- |
| **1. Finish voice** (already approved) | Dictation that is proven in daily use | Permissions, the live try, the code review |
| **Checks 1 and 2** | The answer to "will meetings work on my Mac, in my Arabic?" | Obada's yes to one test call |
| **2. The window** | Home, History, fixing words, word packs, everything in one place | Phase 1 tried live before it is called done |
| **3. Meetings, to transcript** | Start, stop, and a searchable transcript of you and the others, all on the Mac. Copy it into any AI by hand | Both checks |
| **4. AI accounts** | Dictate Arabic and get English, **and** meeting notes with decisions and tasks. One connection, two uses | Phase 3 for notes; translation does not need it |
| **5. Who and when** | Speaker 1, 2, 3 with names you give; "You are in a call, start?"; titles from the calendar | An Arabic test of speaker separation |
| **6. Later, if wanted** | Live text, "what did I miss", questions across meetings | |

**Where translation went.** It was phase 2 in the approved design and becomes half of phase 4. The sign-in, choice of model, failure
handling and privacy text are the same work for translation and for notes, so it is built once. If translation matters more to Obada than
meetings, phases 3 and 4 can swap: nothing in translation needs meetings.

**Done means**
- Phase 2: a word fixed in History comes out right the next time; search finds "إجتماع" from "اجتماع"; both languages and both appearances
  checked by eye; dictation speed unchanged.
- Phase 3: a one-hour call with no lost stretch; killing the app in the middle loses less than 5 seconds; a refused permission is noticed
  within a minute; unplugging a headset keeps recording.
- Phase 4: on ten made-up meetings with planted traps (a proposal nobody agreed to, a task nobody took, a question to answer), no invented
  date or number, no question answered, and at most one wrong owner suggested.
- Phase 5: speakers mostly right on public Arabic recordings. If not, "the others" stays one speaker.

## Risks

| Risk | What we do |
| --- | --- |
| The microphone goes quiet during calls | Check 1, before building |
| No listener is good enough on real meetings | Check 2, before building |
| Recording is silent without an error | Both levels always visible, a warning for a dead track, and the gap marked in the transcript |
| Notes invent something | The rules above; sources one click away; owners as suggestions |
| The others were not told | Ready message, visible pill, no automatic start |
| A work meeting's text goes to a personal AI account | Off by default, chosen separately from translation, named on the page |
| A service changes its rules for subscriptions | Each can be turned off alone; API key instead; recheck before phase 4 |
| Echo on speakers puts others' words in your mouth | Suggest headphones; remove echo after the call; drop repeated lines |
| Everything on the Mac is recorded, music and alerts too | Said on the start sheet |
| Battery use is unknown | Measured in phase 3 on battery. Writing can wait for power |
| A 16 GB Mac is tight for QwenCleo or Jais during a call | Writing starts after the call, and one large model is loaded at a time |

## Changes this asks of the approved phase 1 design

Approved with this document on 2027-01-01.

1. **TinyASR version.** Ours predates a fix for speech lost after a pause in file mode, which dictation also uses. One synthetic test here
   did not show the loss. Move to a version with the fix (`82df8aa` or later), rerun the tests, and check the
   [open security report](https://github.com/dkaraush/tinyasr/issues/176).
2. **Microphone permission text** says Ehki listens "only while you hold the key". Untrue once meetings exist, and already incomplete for hands-free.
3. **"Audio is dropped after the transcript"** becomes: the last dictation stays in memory until the next one, or 5 minutes, for Undo and Retry.
4. **"Your voice is never saved"** in the README, and "no audio file is written" in the design. True for dictation. Add: except meetings you start.
5. **History** moves from phase 3 to phase 2, and **translation** from phase 2 to phase 4.
6. **"The last text is kept until the next one or Quit"** becomes History, which can be turned off.
7. **Vocabulary "when it fits"** cannot be done by rules. It moves to phase 4.
8. **QwenCleo and silence.** Its base model writes text on most non-speech clips when told the language. Ehki gives no language and runs TinyASR first, so dictation is
   covered. Keep both.
9. **Google's terms** in `docs/plan.md` (the table under "How each provider can connect") are out of date. They changed about 2026-11-30.

## Calls made here, for Obada to check

- Meeting audio is deleted after 7 days; text stays until deleted.
- Dictation audio is still never written to disk, so History has no playback.
- Every task owner needs your click, even when it is you.
- ~~No streaks, scores or "time saved".~~ Changed 2027-01-02: the Numbers page shows time saved, speaking speed and a daily streak ([#27](https://github.com/obadasemary/Ehki/issues/27)).
- The Dock icon appears only while the window is open.
- Notes are written in the language of the interface unless changed; the transcript stays as spoken.
- Speaker separation waits for phase 5. Until then it is "you" and "the others".

## Left to the builder

The file format inside `Library`, the audio format, how echo removal is tuned, which runtime loads Cohere if it wins, exact spacing and
motion within the mockup, and the word packs' contents.
