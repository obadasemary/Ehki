# How Wispr Flow, Estarsel and similar dictation apps are laid out

Public web research, done 1 January 2027. No account was created, nothing was installed, and no app was opened.

How to read it:
- Every fact has its source beside it. "UNCONFIRMED" means it comes only from a secondary source, one person's report, a competitor, or an image too blurry to read with certainty.
- "Seen in an image" means I looked at a public screenshot or video frame. Products change weekly, so each image has its date.
- Prices are as of the date given and will change.
- Wispr help pages show "last updated N days ago" instead of a date. Where that matters it was "8 days ago" on 1 January 2027, so about 24 December 2026.

---

## 1. Wispr Flow

### 1.1 The main window (they call it the Hub)

**Sidebar order, newest clear full screenshot, 13 July 2026, version 1.6.11** ([image](https://cdn.prod.website-files.com/682fa12727f78b943ed45584/6a5546256f3274b2b7716a4b_CleanShot%202026-07-13%20at%2013.09.32.png), from [What's new](https://wisprflow.ai/whats-new)):

1. Home
2. Insights
3. Dictionary
4. Snippets
5. Style
6. Transforms
7. Scratchpad

Bottom group: invite your team, Get a free month, Settings, Help.
Top of the window: a button that collapses the sidebar on the left; theme (sun or moon), notification bell and account icon on the right.

The sidebar collapses to icons only (seen in the June 2026 images on [What's new](https://wisprflow.ai/whats-new)). The window also opens from the menu-bar icon > Open Wispr Flow ([Flow Bar](https://docs.wisprflow.ai/articles/5002934560-why-is-the-wispr-bar-is-not-appearing-or-disappearing)).

**Newer order, 19 October 2026, dark mode** ([image](https://cdn.prod.website-files.com/682fa12727f78b943ed45584/6ad6374a4e48552bfc782017_ui_dark_dictation_480x240.png)): Dictation, Notetaker, Insights, Dictionary, Snippets, Style, and more below the crop. The help centre says Home is "labelled Dictation in some layouts" ([Auto Cleanup](https://docs.wisprflow.ai/articles/4283510616-auto-cleanup-control-how-much-flow-edits-your-dictation-beta)). The complete sidebar as it looks today is UNCONFIRMED, because no full screenshot later than July 2026 was found.

**Look.** One rounded white card on a warm off-white window, large serif headings inside cards, pale lavender example boxes, dark outline on the selected choice. Seen in the June and July 2026 images on [What's new](https://wisprflow.ai/whats-new). Light, Dark and System themes since 19 October 2026 (same page).

### 1.2 Home and history

- Heading "Welcome back", then past dictations under "TODAY" with a search icon. Each row is the time on the left and the text on the right. Seen in the [October 2026 image](https://cdn.prod.website-files.com/682fa12727f78b943ed45584/6ad6374a4e48552bfc782017_ui_dark_dictation_480x240.png).
- History is grouped by date and searchable. Pointing at a row shows copy and flag buttons. Home also shows the word count, the shortcut and statistics; the weekly-words card opens Plans and Billing ([Navigating the app](https://docs.wisprflow.ai/articles/5096240724-navigating-the-wispr-flow-app-desktop-ios-and-android)).
- Play the original audio from a row, added 5 August 2026 ([What's new](https://wisprflow.ai/whats-new)).
- The "..." menu has Retry transcript, Undo AI edit / Redo AI edit, Extract audio and Delete transcript. Delete asks first and is permanent ([Retry](https://docs.wisprflow.ai/articles/2503460374-retry-failed-transcriptions), [Delete](https://docs.wisprflow.ai/articles/4465314211-delete-transcripts-and-history-in-wispr-flow), [Auto Cleanup](https://docs.wisprflow.ai/articles/4283510616-auto-cleanup-control-how-much-flow-edits-your-dictation-beta)).
- Failed rows show **Retry**; cancelled or interrupted rows show **Recover**. Audio stays 14 days; after that the text remains but playback and retry go away ([Retry](https://docs.wisprflow.ai/articles/2503460374-retry-failed-transcriptions)).
- A retry from History does not paste; the person copies the result. Dictionary replacements are not re-applied on a retry (same page).

### 1.3 Insights: statistics and streaks

- Version in the June 2026 images on [What's new](https://wisprflow.ai/whats-new): tabs Your Usage, Your Voice, Leaderboard. Tiles: words-per-minute gauge with "Top X%", fixes made by Flow, total words ("You've written 11 complete books"), use by kind of app as bars, a day streak with a calendar grid, longest streak, and Share.
- Redesigned 15 December 2026 into one page, "Your Flow": Streak, Words dictated, Notes recorded, Dictation speed, then meeting topics. Leaderboard stays for teams that have it ([What's new](https://wisprflow.ai/whats-new)). The help article still describes the older tab ([Your usage](https://docs.wisprflow.ai/articles/8760230576-your-usage-tab-track-your-dictation-stats-in-wispr-flow)).
- Word counts and durations are still reported when "Never store my data" is on (same help article).

### 1.4 Dictionary

Source for all points: [Dictionary](https://docs.wisprflow.ai/articles/4052411709-teach-flow-your-words-with-the-dictionary).
- An entry is a word or phrase, up to 60 characters, with an optional "Correct a misspelling".
- Only **one** misspelling per entry, and it is always replaced.
- Personal list, plus Shared for teams. CSV import (up to 1,000 entries), select several to delete, usage counts.
- Can add words by itself when the person corrects a dictation. This is on by default.
- Only the 200 most recent entries per list are sent with each dictation.

### 1.5 Snippets

A trigger phrase (up to 60 characters) becomes saved text (up to 4,000). Fixed text only, no variables ([Snippets](https://docs.wisprflow.ai/articles/5784437944-create-and-use-snippets)). Formatting inside snippets since 29 July 2026 ([What's new](https://wisprflow.ai/whats-new)).

### 1.6 Style and Auto Cleanup

- Tabs across the top: Personal messages, Work messages, Email, Other, Auto Cleanup. Under each, cards such as Formal, Casual, very casual, Excited. **Every card shows the same sentence written that way**, so the choice is made by looking ([Styles](https://docs.wisprflow.ai/articles/2368263928-how-to-setup-flow-styles); seen in the June 2026 images).
- Auto Cleanup levels: None, Light (default), Medium. High was retired ([Auto Cleanup](https://docs.wisprflow.ai/articles/4283510616-auto-cleanup-control-how-much-flow-edits-your-dictation-beta)).
- Styles work in English only ([Features](https://wisprflow.ai/features)).
- Until it is set up, a guided card, "Make Flow sound like you", stands in place of the choices ([Styles](https://docs.wisprflow.ai/articles/2368263928-how-to-setup-flow-styles)).

### 1.7 Transforms, Scratchpad, Command Mode

- **Transforms** (beta): rewrite selected text with a key. Polish is Option+1, Prompt Engineer is Option+2, up to 8 of the person's own, and Option+O shows what changed. Works on 1 to 3,000 words; the result replaces the selection, or opens in Scratchpad if auto-paste is off ([Transforms](https://docs.wisprflow.ai/articles/8068950331-how-to-use-transforms-beta)).
- **Scratchpad** (beta): floating notes window with tabs, pins and older versions, opened with Option+S ([Scratchpad](https://docs.wisprflow.ai/articles/9618237082-using-the-scratchpad-to-save-and-edit-notes)).
- **Command Mode**: speak an edit to selected text. Off by default, under Settings > Experimental, paid only, Fn+Ctrl ([Command Mode](https://docs.wisprflow.ai/articles/4816967992-how-to-use-command-mode)).

### 1.8 Settings and account

**Settings opens as a box over the window, with its own sidebar.** Seen in the [1 April 2026 image, version 1.4.709](https://cdn.prod.website-files.com/682fa12727f78b943ed45584/69cd48504a0c73eedc44a18f_Screenshot%202026-04-01%20at%209.30.47%E2%80%AFAM.png):
- SETTINGS: General, System, Vibe coding, Experimental
- ACCOUNT: Account, Team, Plans and Billing, Data and Privacy
- Version and sync state at the bottom.

Later release notes also mention a Notetaker settings page ([What's new](https://wisprflow.ai/whats-new)). Today's complete list is UNCONFIRMED.

What is inside:
- General: shortcuts, microphone (a ranked list, first available one is used), languages, app language, theme ([Setup guide](https://docs.wisprflow.ai/articles/3152211871-setup-guide), [What's new](https://wisprflow.ai/whats-new)).
- System: show the Flow Bar at all times ([Flow Bar](https://docs.wisprflow.ai/articles/5002934560-why-is-the-wispr-bar-is-not-appearing-or-disappearing)), launch at login and show in Dock (named in the help pages), notification switches for Suggestions, Announcements and Milestones ([Notifications](https://docs.wisprflow.ai/articles/2250194357-customize-notification-preferences-by-category)), auto-add to dictionary, smart formatting (April 2026 image).
- Data and Privacy: see 1.12.

### 1.9 First-run order on Mac

From [Setup guide](https://docs.wisprflow.ai/articles/3152211871-setup-guide) and [Choosing Dictation, Notetaker or both](https://docs.wisprflow.ai/articles/5926242953-product-aware-onboarding-choosing-dictation-notetaker-or-both-macos):

1. Download, then sign in through the browser with Google, Apple, Microsoft, company sign-in or email (an account is required)
2. Welcome, and how did you hear about us
3. Choose Dictation, Notetaker or both
4. Questions about the person and their typing
5. Privacy choice
6. Permissions: Accessibility and microphone, each a card with Allow that ticks itself when granted
7. Microphone test ("Do you see the bars light up?")
8. Shortcut test: press the keys, or edit them
9. Languages
10. Practice dictations (a notifications question also appears during setup; its exact place on Mac is UNCONFIRMED)
11. Time-saved screen
12. The Hub

Quitting midway resumes at the first unfinished page.

### 1.10 The Flow Bar (the floating pill)

- States: resting, recording with moving bars, processing ([First dictation](https://docs.wisprflow.ai/articles/6409258247-starting-your-first-dictation)).
- Clicking the bar starts hands-free ([Hands-free](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free)). It also carries pickers, including one for language ([Move and dock](https://docs.wisprflow.ai/articles/1790396454-move-and-dock-the-flow-bar-on-desktop)).
- Bottom centre by default; can be dragged to the left or right edge; follows the screen in use ([Move and dock](https://docs.wisprflow.ai/articles/1790396454-move-and-dock-the-flow-bar-on-desktop)).
- Right-click offers Hide for 1 hour, with Undo. A switch in Settings hides it permanently ([Flow Bar](https://docs.wisprflow.ai/articles/5002934560-why-is-the-wispr-bar-is-not-appearing-or-disappearing)).
- Hold to talk shows no buttons. Hands-free shows X (cancel) and a square (finish) ([Hands-free](https://docs.wisprflow.ai/articles/6391241694-use-flow-hands-free)).
- Messages ([list](https://docs.wisprflow.ai/articles/4363488655-dictation-starts-but-nothing-is-recorded-cancelled-dictation-and-hold-don-t-tap-notifications-mac-windows)): "Don't tap. Hold down {shortcut}."; cancelled, with **Undo**; "We couldn't hear you"; "Select a textbox first, then dictate", with the text and Copy.
- Failed: a card with Retry and Open History ([Retry](https://docs.wisprflow.ai/articles/2503460374-retry-failed-transcriptions)).
- Length limit 20 minutes, warning at 19 ([Longer sessions](https://docs.wisprflow.ai/articles/4841123325-longer-dictation-sessions-now-up-to-20-minutes)).

### 1.11 Shortcuts (Mac)

From [Shortcuts](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts):
- Hold to talk: Fn, or Ctrl+Option on keyboards without Fn
- Hands-free: Fn+Space, or double-tap
- Paste the last text again: Ctrl+Cmd+V
- Cancel: Esc
- Up to 4 combinations per action, up to 3 keys each, with a message when one conflicts.

### 1.12 Privacy and retention

- Transcription always happens in the cloud ([Data controls](https://wisprflow.ai/data-controls), updated 18 August 2026).
- "Improve the model for everyone" is on by default for Free and Pro; cloud storage of dictations is on by default (same page; [Sync and sharing](https://docs.wisprflow.ai/articles/9609615338-private-cloud-sync-and-data-sharing-preferences-in-wispr-flow)).
- On the computer, history can be kept, deleted after 24 hours, or never stored. With "never", no audio is kept, so a failed dictation cannot be recovered ([Your usage](https://docs.wisprflow.ai/articles/8760230576-your-usage-tab-track-your-dictation-stats-in-wispr-flow), [Retry](https://docs.wisprflow.ai/articles/2503460374-retry-failed-transcriptions)).
- Context Awareness uses relevant text from the app in front and is on by default; screenshots are a separate choice, off by default ([Context Awareness](https://docs.wisprflow.ai/articles/4678293671-feature-context-awareness)).
- App and website names are still sent with sharing off ([Sync and sharing](https://docs.wisprflow.ai/articles/9609615338-private-cloud-sync-and-data-sharing-preferences-in-wispr-flow)).
- Signing out erases the local history (same page).

### 1.13 Platforms, Arabic, price

- macOS 12+ (Apple silicon and Intel), Windows 10/11, iOS 18.3+, Android 13+ ([Requirements](https://docs.wisprflow.ai/articles/1036674442-supported-devices-and-system-requirements)). Linux since 16 December 2026 ([What's new](https://wisprflow.ai/whats-new)).
- **Arabic** is supported. The documentation disagrees with itself about mixing: one page says it "detects one language per dictation, not per word" ([Languages](https://docs.wisprflow.ai/articles/3191899797-use-flow-with-multiple-languages)); the setup guide says to choose several and "mix them in one sentence" ([Setup guide](https://docs.wisprflow.ai/articles/3152211871-setup-guide)). How well it handles Egyptian Arabic mixed with English is UNCONFIRMED; no independent test was found.
- **Price, seen 1 January 2027** ([Pricing](https://wisprflow.ai/pricing), [Plans](https://docs.wisprflow.ai/articles/9559327591-flow-plans-and-what-s-included)): Free has 2,000 words a week on desktop; Pro $15 a month or $144 a year; Growth $23 a month or $216 a year, or $33 and $312 with Notetaker; Enterprise on request; 14-day trial. The free limit is soft at 2,000 and hard at 5,000 ([Word cap](https://docs.wisprflow.ai/articles/4760791189-free-tier-weekly-word-cap-and-bonus-words-remove-desktop-trial-experiment)). Regional prices differ.

### 1.14 What people praise

- Fast, accurate, works in every app, and cleans up rambling: 4.8 on the [App Store](https://apps.apple.com/us/app/wispr-flow-ai-voice-dictation/id6497229487) (about 23,000 ratings, iPhone app) and 4.8 on [Product Hunt](https://www.producthunt.com/products/wisprflow/reviews) (87 reviews), both seen 1 January 2027.
- One analysis of posts on X counted 145 of 182 recommending it without reservation, 27 October 2026 ([Unnudged](https://unnudged.com/catalog/wispr-flow)). UNCONFIRMED, single third party.
- A Product Hunt reviewer names the dashboard: "I love the user dashboard" ([reviews](https://www.producthunt.com/products/wisprflow/reviews)).

### 1.15 What people complain about

- **Reliability.** Outages, failed pastes and lost words ([Unnudged](https://unnudged.com/catalog/wispr-flow)). Wispr itself posted about outages and about cleanup that edited too much on 4, 10 and 17 June 2026 ([What's new](https://wisprflow.ai/whats-new)).
- **Accuracy going down.** One user measured errors rising from 9.0% to 11.2% ([Hacker News](https://news.ycombinator.com/item?id=48548002)). UNCONFIRMED, one person's test.
- **Privacy.** Complaint about Context Awareness reading the screen ([Hacker News](https://news.ycombinator.com/item?id=48531184)).
- **A stuck key that swallowed the space bar.** An engineer's log analysis, 4 April 2026: their shortcut was Option+Space, the app missed an Option release, and it then blocked 145 space presses in under 10 minutes until it was quit. He also found a 694 MB local database and app and website names uploaded with sharing off ([report](https://wensenwu.com/thoughts/wispr-flow-investigation)). First-hand, with log lines, but UNCONFIRMED by anyone else. The names being uploaded matches Wispr's own documentation (1.12).
- **Weight.** "800 megabytes of RAM" from a Product Hunt reviewer on a Windows laptop, repeated by competitors' blogs. UNCONFIRMED, and mostly about Windows.
- **Price, and slow or missing support replies** ([App Store reviews](https://apps.apple.com/us/app/wispr-flow-ai-voice-dictation/id6497229487), [Unnudged](https://unnudged.com/catalog/wispr-flow)).
- **The bar cannot be placed freely** ([Product Hunt](https://www.producthunt.com/products/wisprflow/reviews)).
- Free local copies are a steady theme, for example [FreeFlow on Hacker News](https://news.ycombinator.com/item?id=47040375), 277 points, 16 February 2026.
- The Trustpilot page said "This profile has been removed" on 1 January 2027. The 2.7 score quoted by a competitor, [Voibe](https://www.getvoibe.com/resources/wispr-flow-review/), is UNCONFIRMED.

---

## 2. Estarsel

First Mac release note is v0.9.0, 11 December 2026. Latest: Mac v0.9.15 (30 December), Windows v0.1.8 (31 December) ([release notes](https://estarsel.ai/changelog)).

### 2.1 What is public and what is not

Estarsel's own site shows no screenshot of its main window. What follows comes from three places:
- **Written by Estarsel:** [release notes](https://estarsel.ai/changelog), [support](https://estarsel.ai/support), [vocabulary page](https://estarsel.ai/context-aware-vocabulary), [privacy](https://estarsel.ai/privacy), [pricing](https://estarsel.ai/pricing). Reliable.
- **The founder's video**, 28 December 2026, about minutes 11:28 to 15:30 ([YouTube](https://www.youtube.com/watch?v=ABdKNjApdIs)). I saw only the small preview frames, so layout is clear but small text is not.
- **The official short video** ([YouTube](https://www.youtube.com/watch?v=LxdEbGj7bsw)), for the pill.

**Not visible without an account:** the Settings screen itself, the exact wording on Home, what an opened History item looks like, most error states, and the signed-in web account. That web account has four pages: Overview, Billing, Computers, Data & privacy (menu on [estarsel.ai](https://estarsel.ai/support)).

### 2.2 The main window

**Sidebar, seen in the video: Home, History, Vocabulary, Settings.** Four items. The names match the release notes and support page.

At the bottom of the sidebar, seen in the video:
- a two-way switch for what gets written: **English** or **As spoken**
- a line reminding which key to hold
- the plan and its state (the [release notes](https://estarsel.ai/changelog), v0.9.10, confirm that the sidebar shows the plan name and renewal date)

The exact small wording there is UNCONFIRMED. Look: dark teal with lime accents, logo at the top.

### 2.3 Home

Seen in the video; labels partly UNCONFIRMED because of blur:
- time range choices at the top right
- one large number, which appears to be time saved compared with typing
- a row of four: words, dictations, speaking speed, streak
- a seven-day bar chart
- the plan or trial, with a progress bar

Confirmed by [release notes](https://estarsel.ai/changelog):
- recent dictations on Home with **Fix a word** beside each (v0.9.9)
- a one-line update note with What's new at its end (v0.9.3), shown once (v0.9.7)

### 2.4 History and fixing a word

- Open a dictation > **Fix a misheard word** > click the wrong word > type the right one ([Support](https://estarsel.ai/support)).
- The box shows the sentence as clickable words, right to left for Arabic. Fields: should be; heard as, one line per variant, each set to **When it fits** or **Always**; add another; an optional note saying what the word is; Cancel or Add to vocabulary. A working example is public on the [vocabulary page](https://estarsel.ai/context-aware-vocabulary).
- If the fixed word is an everyday one, such as "aware", it asks whether it is part of a longer name (v0.9.15, 30 December 2026, [release notes](https://estarsel.ai/changelog)).
- **Report a problem...** sends one chosen dictation to them (v0.9.14).
- Recordings can be played back from history ([Privacy](https://estarsel.ai/privacy)). A search box at the top appears in the video, UNCONFIRMED because of blur.

### 2.5 Vocabulary

- Named "Context-Aware Vocabulary" since 28 December 2026 (v0.9.12). Add box at the top, then a list with three columns: the word, heard as, note (seen in the video). Click a word to edit; Undo; a How it works example ([release notes](https://estarsel.ai/changelog)).
- It follows the person to a second computer; history does not ([Support](https://estarsel.ai/support)).
- It no longer offers to read the text on the screen (v0.9.5).

### 2.6 Settings

Known only from text. Four cards, most used first; the microphone is a row in the Dictation card (v0.9.5). Also named: Shortcut, Write it in (with its own shortcut, v0.9.6), App with Contact Support and the update state (v0.9.2, v0.9.5), plan name and renewal (v0.9.10). All from [release notes](https://estarsel.ai/changelog). How long recordings are kept can be changed or turned off ([Privacy](https://estarsel.ai/privacy)). The titles of all four cards are UNCONFIRMED.

### 2.7 Menu bar

Short menu: microphone, How Estarsel Works, Check for Updates. **When something needs attention (a permission, the shortcut, the connection) it appears at the top and opens the fix** (v0.9.5, [release notes](https://estarsel.ai/changelog)).

### 2.8 First run

1. A short look at what it does
2. Sign in, with Google or an emailed code
3. Two permissions: microphone and Accessibility
4. First dictation. It names the microphone in use, press the name to change it, and **a small bar moves with the voice** to prove it is the right one

Sources: v0.9.8 (16 December 2026) and v0.9.13 (28 December 2026), [release notes](https://estarsel.ai/changelog); [Support](https://estarsel.ai/support).

### 2.9 Pill and keys

- Bottom centre: a lime dot, a moving wave, a timer and a badge with the output language, such as "EN" (seen in the [official video](https://www.youtube.com/watch?v=LxdEbGj7bsw)).
- With Bluetooth headsets it says when to wait, when to speak, and what to repeat if the headset cut out (v0.9.11).
- Hold Right Option on Mac, Ctrl+Win on Windows ([Support](https://estarsel.ai/support); [llms.txt](https://estarsel.ai/llms.txt) still gives the older Right Ctrl). Double-tap for hands-free: press once to send, Esc to throw away. Stops after one silent minute, ten minutes at most, countdown in the last minute (v0.9.6).
- When a key cannot be used, it says why and offers one that can (v0.9.8).

### 2.10 What it writes

- **English** (translated) or **As spoken** (each language in its own script) ([Support](https://estarsel.ai/support)). Arabic to English only; no Arabic in Latin letters ([llms.txt](https://estarsel.ai/llms.txt)).
- Egyptian first, with examples in Gulf, Levantine, Iraqi, Moroccan and Sudanese ([home page](https://estarsel.ai)).
- Adjusts writing to an AI assistant or a colleague from the app or site name ([Use cases](https://estarsel.ai/use-cases), [Privacy](https://estarsel.ai/privacy)).
- Its own comparison with Wispr Flow admits there is no published accuracy test ([comparison](https://estarsel.ai/wispr-flow-arabic), 19 December 2026).

### 2.11 Price, platforms, privacy

- **Price, seen 1 January 2027:** 7 days or about 2,000 words free, no card; then **$10 a month plus tax**, unlimited, two computers, sold through Paddle. No free plan afterwards ([Pricing](https://estarsel.ai/pricing)). Full refund within 14 days ([Refunds](https://estarsel.ai/refunds)).
- macOS 15+ on Apple silicon, Windows 10/11 ([Support](https://estarsel.ai/support)). Needs the internet and has no phone app ([llms.txt](https://estarsel.ai/llms.txt)). Downloads exist only for Mac and Windows ([download](https://estarsel.ai/download)).
- **Not on-device.** Audio passes through its server to a speech company and a language-model company in the US. It asks the speech company to delete its copy once the text is ready (backups may last 30 more days); the language-model company receives the transcript, the word list and the app or site name, and deletes them within 30 days. It says nothing is used for training. Text stays on its own server for an hour at most; a reported dictation is kept up to 90 days. History is encrypted on the computer; recordings stay there for 30 days by default ([Privacy](https://estarsel.ai/privacy)). The page names the two companies only on request.

### 2.12 What people say

The product is three weeks old. No independent review or Product Hunt page was found, and its X page could not be read. The evidence is 202 of 278 comments under the [founder's video](https://www.youtube.com/watch?v=ABdKNjApdIs), read 1 January 2027, so it leans towards his followers.
- **Praise:** the idea, the design, Arabic that works; several say they tried it and will subscribe.
- **Complaints and requests:** $10 a month is a lot for some, and they want a cheaper limited plan; ready word lists for law, medicine or engineering; Linux; open source; "why pay when the models already understand Arabic".

---

## 3. Other apps, one or two ideas each

Licences read from each repository on 1 January 2027. GPL code cannot be copied into an app under a more permissive licence; ideas can be.

| App | Licence | Worth noting |
|---|---|---|
| Superwhisper | Closed | See below; the closest public match to what Ehki needs |
| [MacWhisper](https://www.macwhisper.com/) | Closed | Drop a file on the window to transcribe it |
| [VoiceInk](https://github.com/Beingpax/VoiceInk) | GPL-3.0 | If pasting fails, the text stays on the clipboard; settings can change by app or website |
| [Handy](https://github.com/cjpais/Handy) | MIT | One shortcut both holds and taps; stays deliberately small |
| [TypeWhisper](https://github.com/TypeWhisper/typewhisper-mac) | GPL-3.0 | Ready word packs with an on/off switch; Failed as its own filter in History |
| [FluidVoice](https://github.com/altic-dev/FluidVoice) | GPL-3.0 | Live text while speaking; a storage limit for history; advanced features off until asked for |
| [Aqua Voice](https://withaqua.com/) | Closed | Select text, hold the key, say the change |
| [Willow](https://willowvoice.com/) | Closed | Little of its interface is public |

Other open-source apps under the MIT licence, so their code could be reused with credit: Handy (above), [OpenWhispr](https://github.com/OpenWhispr/openwhispr) and LocalScribe.

**Superwhisper** ([Home image](https://superwhisper.com/docs/get-started/history), seen):
- Sidebar: Home, Dictate, Meetings, Vocabulary. Bottom: Help, Settings, What's new.
- Home is one card with three facts (**shortcut, microphone, stats**) and then the dictations grouped by day. Each row has the text, then the app's icon, name and time. There is no History item in the sidebar: scrolling Home turns it into the full history, and the menu bar has History...
- An opened row has a player and a switch between the cleaned text and the **raw** text, plus Copy, Delete, Process again and Report issue.
- Vocabulary words and replacements share one list; a replacement shows an arrow. It warns that too many words can make recognition worse ([Vocabulary](https://superwhisper.com/docs/get-started/interface-vocabulary)).
- Menu bar dot: yellow loading, red recording, blue processing, green done ([Menu bar](https://superwhisper.com/docs/get-started/interface-menu-bar)).
- Settings is a sheet over the window ([Settings](https://superwhisper.com/docs/get-started/essential-settings)).
- The recording window has a full and a mini size; the mini one can stay as a small indicator. A waveform that stays still means: check the microphone. Cancel is immediate under 30 seconds and asks first after that ([Recording window](https://superwhisper.com/docs/get-started/interface-rec-window)).

**What too many pages looks like.** TypeWhisper's [Settings window](https://github.com/TypeWhisper/typewhisper-mac) has 19 sidebar entries, and VoiceInk's [README image](https://github.com/Beingpax/VoiceInk) (an older version; its menu bar says Friday 28 February, which is 2025) has 12, including Permissions and Audio Input as pages of their own. Both seen.

---

## 4. Suggestions for Ehki (my judgement, not sourced facts)

**Borrow**
1. A short sidebar like Estarsel's: Home, History, Vocabulary, Settings.
2. The English / As spoken switch always visible in the sidebar, and the same badge on the pill.
3. Fix a word by clicking it in the sentence, with several "heard as" lines, a note, and When it fits / Always. A note and "when it fits" need something that understands the sentence; a rules-only app can offer only Always honestly.
4. First run that ends with a real dictation, the microphone's name and a moving bar.
5. Problems at the top of the menu, each opening its own fix.
6. Undo after Esc, and Recover or Retry in History. Losing words is the worst failure.
7. A raw / cleaned switch on each History item, which also shows whether the listener or the cleanup made the mistake.
8. Superwhisper's Home card: shortcut, microphone, stats, then today's dictations.
9. Each choice shown as the same sentence written that way. This suits the two listeners and the two outputs.
10. Ready word packs, which Estarsel's viewers asked for.

**Avoid**
1. Growing a sidebar of 7 to 19 items.
2. Settings as a second sidebar in a box over the first.
3. Invite, upgrade, leaderboard and milestone items. Ehki sells nothing.
4. Data sharing on by default. With translation on, say plainly that the text leaves the Mac.
5. Silent heavy editing. Always keep what was actually said.
6. Holding back key presses without a safety release. If a modifier can get stuck, normal typing breaks (1.15).
7. One misspelling per word, as in Wispr. Arabic needs several.

---

## 5. Not confirmed

- Wispr's complete sidebar and Settings list as of today; the last clear images are July and April 2026.
- Wispr's real quality on Egyptian Arabic mixed with English.
- Wispr's memory use on a Mac, its Trustpilot score, and the April 2026 report beyond its author.
- Estarsel's exact Home labels, sidebar small text, Settings screen, opened History item and error states.
- Independent opinions of Estarsel, and any accuracy figure for it.
