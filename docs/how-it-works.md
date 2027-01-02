# How Ehki works

```
your key → microphone → listener → cleanup → (English, if you turned it on) → the text field
```

1. **Key.** Ehki watches for the keys you chose. Pressing another key while holding cancels, so Option still types special characters.
2. **Microphone.** The sound of a dictation is kept in memory only. Recording stops by itself after 5 minutes and keeps what was said.
3. **Listener.** TinyASR always hears first. It decides whether anyone spoke, and its text is the backup if QwenCleo or Cohere 2B fails.
4. **Cleanup.** Fixed rules, no AI: remove fillers such as "اممم", remove a small word repeated by accident, fix spaces, and apply the word list. ميرج becomes merge, and للميرج becomes للـ merge. Numbers joined by نقطة, دوت, point or dot become digits: ثمانية عشر نقطة ثلاثة نقطة واحد is written 18.3.1. Whole numbers from 11 up and clock times become digits too, in Arabic and English: تلتمية اتنين وتمانين is written 382, and الساعة عشرة إلا تلت is written الساعة 9:40. Small numbers stay as words, and so does anything that can be read two ways, such as مية or ألف alone, or digits said one by one. What you said is never rephrased here.
5. **English, only if you turned it on.** Text with Arabic in it goes to the one translator you chose, with instructions to translate it and never to answer it. Ehki waits about 10 seconds, a little more for long text, and 10 more for Claude Code and Antigravity, which have to start first. Gemma 4 on this Mac also gets 10 more, and more again for long text. If it fails, the text is not sent to another translator. Any problem means the text from step 4 is written, and the pill says why. Esc stops it.
6. **Writing.** Ehki writes straight into the field when the app allows it, and checks that it landed. In browsers, terminals and apps built on Electron it pastes, then puts your old clipboard back when it can.

If the field changed while you spoke, nothing is written there. The text waits on the small pill with a **Copy** button. Ehki never presses Return for you.

## Where things run

TinyASR runs inside Ehki. QwenCleo and Cohere 2B run in helper processes, so a crash there cannot lose your dictation. They start loading when you start speaking, and leave memory after 15 minutes without use. Settings can keep them ready. Gemma 4, if you downloaded it to translate, runs the same way in its own process, reachable from this Mac only and behind a one-time key.

## Where things are kept

Everything is in `~/Library/Application Support/Ehki/`: your words, the downloaded models, your history and your meetings. History and meetings are encrypted with a key in your Keychain. If you connect ChatGPT, its sign-in is one item in your Keychain and nowhere else. An API key for Claude or Gemini is kept the same way. Downloaded models are checked against a fixed checksum before they are used.

## Connecting ChatGPT

Ehki opens OpenAI's page in your browser and listens for the answer on `127.0.0.1` only, for up to 5 minutes. It follows OpenAI's [rules for open-source apps](https://developers.openai.com/siwc/token-sharing-open-source/sign-in): a one-time code with PKCE, a checked identity, and an app ID that OpenAI issues to you, so there is no shared key in this repository. Ehki never reads the sign-in of another app.

**Disconnect** removes the tokens from the Keychain and asks OpenAI to end the session. The app ID and a random number for this Mac stay, so connecting again does not register Ehki twice.

## The other translators

Several can be connected at once. Each has its own model, thinking level and switch, and one is chosen to translate. Nothing is sent to the others. Removing or switching off the chosen one turns **Write in English** off.

| Translator | How it works | What the rules say (read 2027-01-02) |
| --- | --- | --- |
| Claude Code | Ehki runs the `claude` already on your Mac, signed in by you | Unclear. Apps may not offer a Claude sign-in or [send requests through a plan](https://code.claude.com/docs/en/legal-and-compliance) for their users, but people may sign in to the unmodified Claude Code themselves |
| Claude API | Your own API key | The [Commercial Terms](https://www.anthropic.com/legal/commercial-terms) apply, and they are "not for consumer use" |
| Antigravity | Ehki runs the `agy` already on your Mac, signed in by you | The [terms](https://antigravity.google/terms) allow running it unmodified from another app, but not as a "raw model proxy", and an [older answer from Google](https://discuss.ai.google.dev/t/can-a-third-party-desktop-app-run-the-official-antigravity-cli-with-the-user-s-own-google-ai-pro-ultra-subscription/190447) said no for personal plans |
| Gemini API | Your own API key | The [terms](https://ai.google.dev/gemini-api/terms) say professional use, "not for consumer use", 18 or older, and paid keys only for apps offered in the EEA, Switzerland and the UK. Google may use text sent with a free key |

Ehki says this in short before it connects any of the four. It never shows a Claude or Google sign-in of its own, and never reads the sign-in of `claude` or `agy`.

**When it runs a program**, Ehki gives it no tools for your files, commands or the web, and a working folder with nothing of yours in it. If `agy` reports using any tool, Ehki throws the answer away. The dictation goes in through standard input, never as an argument other programs could see. Esc or the time limit ends the program. Claude Code is asked not to save the chat; its debug logs, if you turned them on, may still keep the text. `agy` always saves chats, so Ehki deletes its own after each translation, when it opens, and when you disconnect. A copy can stay if that fails.

## Updates of tools and models

**Claude Code and Antigravity.** A connected one shows its version, read with `--version`. When that part of Settings is on screen, at most once a day, Ehki asks for the newest version at the place this copy came from, with a plain request that says only `Ehki`. **Update** runs the official updater of that place. Ehki never uses `sudo`, never updates by itself and never reads a sign-in or the tool's settings.

| How it was installed | Where the newest version is read | What **Update** runs |
| --- | --- | --- |
| Claude Code's installer | `downloads.claude.ai` | `claude update` |
| Antigravity's installer | Google's release list for `agy` | `agy update` |
| Homebrew | `formulae.brew.sh` | `brew upgrade --cask …` |
| npm, in a folder you can write to | `registry.npmjs.org` | `npm install -g …` |
| It belongs to the Claude app | `downloads.claude.ai` | Nothing. **Open Claude** opens the app, which has its own updates |
| Another way | As its installer | Nothing. Ehki says a newer one exists |

The update counts only if `--version` is newer afterwards. If the updater says it is fine but nothing changed, as on Claude Code's slower `stable` channel, Ehki stops offering that version. An updater that runs for over an hour is stopped.

**Lists of models** come from the tool or the account each time Settings opens, so a new model shows without a new Ehki. Two things are fixed in Ehki: the thinking levels of each Gemini API model, because Google's list does not give them, and the four Claude names used if Claude Code gives no list.

**QwenCleo, Cohere 2B and Gemma 4** are pinned by checksum, so a newer file reaches people only through a new Ehki, after it was tested. Ehki writes the checksum of each downloaded file in `checked.json` next to it. If that is not the one this Ehki pins, **Update** appears. The old file keeps working while the new one downloads to a folder beside it, and the two folders are swapped only after every checksum is right. This needs free space for both.

To ship a newer file, change its address, size and checksum in `ModelStore.swift` and keep its `name`, which is its name on disk. The first time, also pass the old files as `firstFiles`, so that copies from before `checked.json` are still recognised.

The idea of asking each install's own source, and of checking the version again afterwards, comes from [T3 Code](https://github.com/pingdotgg/t3code). No code was copied.

## Translating on this Mac

**Translate on this Mac** downloads Gemma 4 12B from Google's page on Hugging Face, only when you press **Download**. Ehki checks the free space first, and the file's checksum after. A paused download continues from where it was.

It runs with the same `llama-server` as QwenCleo, in a process of its own. It starts loading when you start speaking, if it is the chosen translator and **Write in English** is on. It leaves memory after 15 minutes without use, and when Ehki quits or crashes.

It gets the same instructions as the others, with thinking off. If a number written in digits is missing from the English, your own words are written instead. The check first rejected 2 of 48 good lines, so it was loosened; after that it rejected none of them, and none of 63 others. It is weak for numbers up to 12, because words such as "one" or "second" count as the number. It cannot catch a wrong number that you said as a word, or one that keeps the digit, such as 7:20 for "7 less a third" (6:40). [How it was chosen](research/2027-01-02-local-translation.md).

Another one can be added with one more `TranslationService`.

## Meetings

This is a trial. Nothing starts by itself.

```
microphone + sound of the Mac → two encrypted files → echo removed, without headphones → pieces of up to 12 seconds → Cohere 2B → transcript → (notes, if you chose who writes them)
```

- **Recording.** Your microphone is one track and the sound of the Mac is the other, on one clock. Both are written about every second, so a crash loses little. Everything the Mac plays is recorded, not only the call. While you dictate, your track is silent.
- **Without headphones.** The others also reach your microphone. After the call Ehki compares the two tracks, takes their voices out of a copy of yours, and writes your words from that copy. The recording itself is not changed, and the copy is deleted once the transcript is written. Then a line of yours with the same words as theirs, said while they were talking, is kept only as theirs. Lines under 4 words are never removed. With headphones, or when no echo is found, your sound is left as it is. It is [tested on made calls](research/2027-01-02-echo.md), not yet on a real one.
- **Transcript.** It is written after the meeting. A piece that may not be speech is kept and marked **Not sure**. Sound that was not written is shown as a gap. These two rules come from [one lecture test](research/2027-01-02-lecture-test.md) and are not proven on calls.
- **Notes.** The model collects points first, and each must copy words from one line. Ehki drops a point whose words are not in that line. A date or a number must be in the copied words. A decision needs a later line that agrees. The owner of a task is a suggestion until you accept it. This lowers mistakes and does not remove them.
- **Deleting.** The sound is deleted 7 days after the transcript is ready, or earlier if you ask. Time Machine skips the sound. Exported Markdown is not encrypted.

## Numbers

The Numbers page is counted from that history each time, and no total is stored. [How each number is counted](numbers.md).

## The code

| Folder | What it holds |
| --- | --- |
| `Sources/EhkiCore` | The rules: keys, one dictation from start to end, cleanup, words, where text may go |
| `Sources/EhkiEngines` | The three listeners |
| `Sources/EhkiListener` | The helper process for Cohere 2B |
| `Sources/EhkiLibrary` | Encrypted history |
| `Sources/EhkiTranslation` | The translators: ChatGPT sign-in, API keys in the Keychain, running `claude` and `agy`, Gemma 4 on this Mac |
| `Sources/Ehki` | The app: window, menu bar, pill, microphone, writing |
| `tools/` | The checks behind the numbers in `docs/research` |

## Design notes

These are working notes from building Ehki, kept as they were. Some use its earlier name, Kalam, and some describe plans that later changed.

- [Dictation design](superpowers/specs/2027-01-01-kalam-voice-design.md)
- [Window and meetings design](superpowers/specs/2027-01-01-kalam-interface-and-meetings-design.md)
- [How the listeners were measured](research/2027-01-01-listener-check.md)
- [Other apps compared](research/2027-01-01-alternatives.md)
