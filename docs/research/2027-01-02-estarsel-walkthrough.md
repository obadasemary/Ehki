# Estarsel, screen by screen, and what Ehki should take from it

2 January 2027. Estarsel for Mac 0.9.15, already set up on the Mac it was opened on. Ehki as of commit `3da74e6`. Task: [#22](https://github.com/obadasemary/Ehki/issues/22). Earlier notes from public pages: [interface.md](details/interface.md), section 2.

**How each fact was learned**

| Mark | Meaning |
| --- | --- |
| **Saw** | Seen in the running app, or read from its Accessibility tree |
| **Bundle** | Read in the app's own release notes file, Info.plist, pictures or preference names |
| **Site** | Read on Estarsel's public pages |
| **Infer** | My conclusion, not shown anywhere |

Ehki facts come from its source and the pictures in `docs/images`. No Estarsel setting was changed, nothing was recorded, and no code was extracted. Any number in a sketch is invented.

## The short answer

1. **The Accessibility step could not be seen.** It appears only during a real first run. What follows about it is thin, and the design proposed for Ehki is ours, not a copy of theirs.
2. **Estarsel teaches before it asks.** Four short screens show the result first. Ehki starts with permissions.
3. **Its statistics are good because they are explained.** One main number with its calculation one click away, and every number says which period it covers.
4. **Ehki's approved design says no streaks, scores or "time saved".** A statistics page needs Obada's decision on that line.
5. **Ehki is ahead on privacy, choice of keys, microphone testing and fixing text.** None of that should be traded away.

## 1. First run

### What happens

| Step | What it does | Source |
| --- | --- | --- |
| 1. The promise | One headline, one sentence, and an Arabic sentence beside its English result | Saw |
| 2. How to speak | Hold, speak, let go. The three lines light up in turn while a pretend chat window fills. Names the key the person really has | Saw |
| 3. Two ways to write | A switch between English and As spoken that changes the example, including a sentence where the speaker changes their mind | Saw |
| 4. Fix a word | Four numbered lines beside an animation: a wrong word in History, the fixing window, then a second sentence where the same sound is left alone because the meaning differs | Saw |
| 5. Sign in | Google, or a code by email. The trial starts here | Bundle, Site |
| 6. Two permissions | Microphone, then Accessibility | Bundle, Site |
| 7. First dictation | Names the microphone, lets you change it, and a bar moves with your voice while you hold the key | Bundle |

Steps 1 to 4 can be replayed from the menu (**How Estarsel Works**), which is how they were seen. In the replay you can close it at any point, go back and forward, or press one of four dots. Whether the real first run also lets you skip is unknown.

Two bundled pictures were not in any of the moments captured from the replay: a character listening with a hand to its ear, and two characters celebrating. **Infer:** they belong to the first dictation, one while you speak and one when it works.

### The Accessibility step

| Question | Answer |
| --- | --- |
| Why does it ask? | To put text at the cursor in other apps (Site) |
| Where does it send you? | Support says Privacy & Security, with no more detail (Site) |
| What does it show while waiting? | **Unknown** |
| How does it notice the switch is on? | **Unknown** |
| Does it need a restart? | **Unknown.** No page mentions one |
| What if the permission is lost later? | The problem appears at the top of the menu and opens the fix (Bundle, 0.9.5). Not seen, because nothing was wrong |

The app has no text files for its screens, only release notes, so these texts cannot be read without extracting code.

### Against Ehki

| | Estarsel | Ehki now |
| --- | --- | --- |
| Before asking for anything | Four screens that show the result | Title, one line on privacy, then permissions |
| Layout | One idea per screen | One page: permissions, three listeners, practice |
| Account | Required | **None. Better** |
| Microphone proof | Bar while you hold the key | **Bar as soon as it is allowed, and it says "Ehki hears you". Better** |
| Accessibility | Not seen | A row with **Allow…**, which turns to "Allowed" within about a second |
| Finish | Ends with a first dictation | **Done** works as soon as both permissions are on, even if nothing was ever dictated |
| See it again | From the menu | Not possible |

**Weak points in Ehki's Accessibility step** (from `AppModel.askForAccessibility` and `FirstRunPage`):

- **Allow…** asks macOS to show its own message and also opens System Settings, so two windows can arrive together.
- Nothing says what to do in System Settings, or that Ehki is waiting.
- When the switch goes on, the row changes but Ehki stays behind System Settings.
- The known trap, where the switch looks on but belongs to an older build, is explained only in `docs/troubleshooting.md`.
- If the permission is on but the key listener still fails to start, Ehki retries quietly and shows nothing.

## 2. Home and statistics

All **Saw**, unless marked.

| Part | What it shows |
| --- | --- |
| Period | Today, 7 days, 30 days, All time |
| Main number | Time saved, very large, with a sentence naming the period and the typing speed it is compared with |
| Typing speed | Click it to change it; it was 40 words a minute here. The same small window explains the sum: time to type those words, minus the time spent speaking **and waiting** |
| Four numbers | Words, Dictations, Speaking speed, Streak (with the best one) |
| Chart | Words per hour for Today, per day for 7 and 30 days, per week for All time. Empty slots keep a thin line. Each bar names its date and count |
| How you spoke | One bar split between Arabic and English, then the apps used most |
| Recent | The latest dictations, each with Copy. Only the first row showed **Fix a word**. One tip that can be hidden |

**What makes it good**

- **Every number says its period.** Speaking speed and Streak stay "all time" when the period changes, and say so.
- **The boast can be checked.** Waiting is subtracted, and your own typing speed can be used.
- **The chart's unit follows the period**, so it is never one lonely bar for a day or hundreds for a year.
- **It reads well aloud.** Each bar and number has a full spoken label.

**What is weak**

- For a new user the main number is a few seconds in very large type, which says almost nothing.
- All time counts by week, so a new user's first week is a single wide block.
- Dictations where nothing was heard are in History but seem not to be counted, and Home does not say so. (Infer)
- Words seem to be counted in the written text. In English mode that is the translation, not what was said. (Infer)

**Ehki now:** problems first, then keys, microphone and listener in one row, then today's dictations with **Fix a word** on every one, then a single line with this week's words. Better for getting something done, and weaker for looking back.

## 3. The other screens

| Screen | Estarsel (Saw) | Better there | Better in Ehki |
| --- | --- | --- | --- |
| **History** | Search, days, a "Reported" filter. A side panel shows what you said, what was written, playback, length, word count, app and microphone. Attempts where nothing was heard are listed | The list stays visible beside the opened item. Failed attempts leave a trace | Search matches Arabic spelling variants. No sound is ever saved |
| **Fix a word** | Click a word, then: should be, heard as, When it fits or Always, a note | Works from the original Arabic even when the output is English. The note helps it judge by meaning | **Corrects the saved text, shows the result first, and can fix several words together.** Warns about ordinary words |
| **Vocabulary** | One box both adds and searches. The empty page gives a real example | The example teaches the idea in one sentence | Ready word packs |
| **Settings** | Four cards: Dictation, Account, History on this Mac, App | States facts in place: how many items are kept and their size, when it last checked for updates | Several keys, each with its own style. Choice of listener, spoken language, interface language and Dock |
| **Menu bar** | Open, Add Word, Write in English, Microphone, Paste Last, Copy Last, Settings, How Estarsel Works, updates, Quit | Add Word, microphone choice, Paste Last | Start and stop without a key, Retry, listener choice |
| **Sidebar** | The output switch and a "Ready · hold right ⌥" line on every page | You always know it is ready and which key to hold | Calmer: no account, trial or sales button |
| **Pill** | Only the drawing in the intro: a dot, a wave, and EN | Shows the output language | Shows the app that will get the text, a timer, and buttons for Undo, Retry and Copy |

### What Estarsel does that Ehki does not

| Feature | For Ehki |
| --- | --- |
| Translate Arabic to English | Already in [#9](https://github.com/obadasemary/Ehki/issues/9). The biggest real difference |
| Tidy a sentence when you change your mind | Needs a language model, so it belongs with #9 |
| Choose by meaning when a word applies | Same |
| Statistics | Proposed below |
| A short look that can be replayed | Proposed below |
| Paste Last, Add Word, microphone in the menu | Small, proposed below |
| Help for Bluetooth headsets: when to wait, when to speak (Bundle, 0.9.11) | Worth a test with a real headset first |
| Hands-free stops after a silent minute (Bundle, 0.9.6) | Worth considering. Ehki has a time limit but no silence limit |
| Play back recordings, report a dictation, vocabulary on two computers | **No.** Each needs saved sound or a server |

### What Ehki does that Estarsel does not

- Works without the internet, an account or a subscription, and the voice never leaves the Mac. Estarsel sends sound to its server (Site).
- Is open source, with a choice of three listeners.
- Has an interface in several languages. Every Estarsel screen seen was in English only.
- Never keeps text written in a password field. Estarsel now pastes there too (Bundle, 0.9.12); whether it keeps that text is unknown.

## 4. Changes for Ehki, most useful first

| # | Change | Why | Size |
| --- | --- | --- | --- |
| 1 | Accessibility step that guides, waits and returns | The step most likely to lose a new person | Medium |
| 2 | First run in steps, ending with a real dictation | Proves it works before the person leaves | Medium |
| 3 | Numbers page, from local history only | Asked for, and most of the data is already there | Medium |
| 4 | A short look before the permissions, replayable from the menu | Shows why the permissions are worth giving | Medium |
| 5 | "Ready · hold …" at the bottom of the sidebar | Answers "is it on, and which key?" on every page | Small |
| 6 | Menu: Paste last dictation, Add a word…, Microphone | Saves opening the window | Small |
| 7 | Settings: number of saved dictations and their size | Makes the privacy promise something you can see | Small |
| 8 | A real example on the empty Words page | Teaches the idea when it is needed | Small |

Order of work: 1 and 2 together, then 3. Items 5 to 8 can go in at any time.

### Sketch A: first run

Four steps, one at a time, with Back. Ehki's own colours and system controls, no characters.

```
 1 See it          2 Microphone       3 Accessibility      4 Try it

 One Arabic        Allow…             see below            Hold Option ⌥ and say
 sentence being    then the name,                          anything.
 written, and      a menu to change                        [ your text lands here ]
 "Your voice       it, and the level                       It works. That is all.
 stays here."      that moves                              [ Start using Ehki ]
```

- Listener choice leaves the first run. TinyASR is built in, so nobody has to choose. Step 4 can end with one line: "Want better English words? See Listeners."
- Step 4 finishes when a dictation really arrives in the box. **Skip for now** stays available, so a silent room never traps anyone.
- If nothing is heard in step 4, it says so and shows the microphone row again.
- Anyone who already has both permissions goes straight to step 4.

### Sketch B: the Accessibility step

```
 BEFORE                                    WAITING (small panel, stays above System Settings)
 ┌──────────────────────────────────────┐  ┌──────────────────────────────────────┐
 │ Let Ehki write for you               │  │ Turn on the switch beside Ehki       │
 │ To notice your key and put text      │  │   [icon]  Ehki              ( ○──)   │
 │ where your cursor is.                │  │ ◌ Waiting for the switch…            │
 │ It does not save what you type.      │  │ [ It is not in the list ]            │
 │             [ Open System Settings ] │  │ [ It is already on ]                 │
 └──────────────────────────────────────┘  └──────────────────────────────────────┘
```

| State | What Ehki does |
| --- | --- |
| Not allowed | One button, and **one** window. Test whether macOS's own message is enough to add Ehki to the list; if so, do not also open System Settings |
| Waiting | The panel stays visible without taking the keyboard. The existing one-second check watches for the change |
| Turned on | Tick, panel closes, Ehki's window comes back to the front, next step opens |
| Not in the list | Shows Ehki in Finder, to drag into the list or add with + |
| Looks on, still not working | Offered by button, and by itself after about 30 seconds: switch off and on; if that fails, remove Ehki with − and add it again |
| Allowed, but the key listener will not start | Says so, and offers to reopen Ehki |
| Turned off later | The notice already on Home opens this same panel |

"It does not save what you type" must be checked against `KeyMonitor` before it is used.

### Sketch C: the Numbers page

```
 Numbers

 This week you wrote 1,240 words in 38 dictations.        [ This week  ▾ ]
 About 33 words each. Most of them on Tuesday.

 Where you wrote
   Notes      ██████████████  520
   Mail       ███████████     410
   Messages   ████████        310

 When
   Sat  ██            Tue  ██████████     Thu  █
   Sun  █████         Wed  ███            Fri  ██████
   Mon  █

 Letters: 76% Arabic, 24% English

 Counted on this Mac, from the history you keep.
```

It differs from Estarsel's on purpose: a sentence instead of a giant number, apps first, rows instead of columns, one period menu, and nothing that praises or scores.

**What the encrypted history can already give**

| Number | From today's records? | Note |
| --- | --- | --- |
| Words, dictations, average length | Yes | Same word count as Home |
| Words per hour, day or week | Yes | From the date |
| Most used apps | Yes | From the app name |
| Arabic and English split | Partly | Count letters in the written text and call it **letters written**. TinyASR can write English words in Arabic letters, so "how you spoke" would be untrue |
| Speaking speed | **No** | A record has no length. It needs one new optional field, and only new dictations would have it |
| Time saved | **No** | Needs length **and** waiting time, plus a typing speed from the person |

**How it behaves**

- The history library does the counting, over the entries it already holds in memory. Nothing new is stored for the first version, and nothing leaves the Mac.
- History off: the page says there is nothing to count, with a button to Settings. Anything kept from before is still counted and labelled.
- 30 days: the last choice disappears, because nothing older exists.
- Deleting a dictation removes it from the numbers. Deleting all history empties the page. No hidden total survives, and the page says so.
- Fewer than about ten dictations: show words and the list of apps, without a chart.
- Every number names its period. Every bar has a spoken label with date and count. Arabic runs right to left, time included.
- Home keeps its one line for this week, and that line opens the page.

**If length is added:** save the length of the recording and the waiting time as optional values inside the encrypted record, so old records still open. Average only over records that have them, and say "since" with the date it began.

## 5. Decision for Obada

The approved [interface design](../superpowers/specs/2027-01-01-kalam-interface-and-meetings-design.md) says "No streaks, scores or 'time saved'". Estarsel's page is built on two of them.

| Choice | What it means |
| --- | --- |
| **A. Numbers without them (recommended)** | Sketch C as drawn. Keeps the rule, needs no new data, and can be built now |
| B. Add speaking speed and time saved | Changes the rule and the saved record. Honest only with the sum shown and the typing speed editable. Starts from zero |
| C. Add a streak too | Not recommended. It rewards daily use, not usefulness |

Saving the length early is worth considering even with A, because past dictations can never get it back.

**Where the page lives** is a second choice. The approved window has a fixed list of pages. Recommended: open Numbers from the "words this week" line on Home, with no new item in the sidebar.

## 6. What could not be seen

- **The real first run:** sign-in, both permissions, waiting, the first dictation, and anything shown when one is refused.
- The pill while listening, and every error. Both need a recording.
- Vocabulary with words in it, its "More" menu, the choices for keeping recordings, and the shortcut recorder.
- The web account, and the menu when something needs attention.

**To see the real first run**, Obada would have to do one of these:

1. **Best: a second Mac or a macOS virtual machine** that has never had Estarsel. Record the screen from the first launch, and stop on the Accessibility step before turning it on. It needs a sign-in, and probably uses the second of the account's two computers.
2. **A new user account on this Mac.** Shows the intro, sign-in and microphone. Accessibility may already be on, because macOS appears to keep that one for the whole Mac. (Infer)
3. **Only the repair state:** quit Estarsel, turn its Accessibility switch off, open it, look at the menu and window, then turn the switch back on.

Its preferences include a value named `onboardingCompleted`. Changing it might bring the first run back, but that was not tried and is not advised.

## 7. Updates to the earlier notes

For [interface.md](details/interface.md), section 2:

- **Home:** periods are Today, 7 days, 30 days and All time. The main number is time saved. The chart is seven bars only for 7 days. "How you spoke" and the most used apps were missing from the notes.
- **Settings:** the four cards are Dictation, Account, History on this Mac, and App.
- **Menu bar:** longer than noted. The full list is in section 3 here.
- **History:** the search box is confirmed, and an opened item is a side panel.
- **Recordings:** the privacy page gives 30 days as the default. The setting also offers "Always".
