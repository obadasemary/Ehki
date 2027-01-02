# Ehki (احكي)

**Speak Egyptian Arabic mixed with English, and the text lands where your cursor is.** A free dictation app for the Mac. Your voice never leaves it.

[بالعربي](README.ar.md) · [How it works](docs/how-it-works.md) · [Fix a problem](docs/troubleshooting.md) · [Contribute](CONTRIBUTING.md)

![A jellyfish made of threads hears a voice and writes its words at the cursor, in Arabic and English](docs/images/intro-en.gif)

- **Works where you type.** Tried in Slack, Claude, Codex, T3 Code, Chrome, Safari and Messages.
- **Arabic stays Arabic, English stays English**, in the same sentence.
- **Your keys.** One key or several together; hold, press once or press twice.
- **Learns your words.** Click a wrong word, fix it once, and it is written right next time.
- **In your language.** Menus in English, Arabic, French, German, Japanese, Portuguese, Simplified Chinese, Spanish and Turkish. It listens to Arabic and English.
- **English when you want it.** Speak Arabic and get English, with your own ChatGPT Plus or Pro plan, or with Claude or Gemini, or with a model that runs on your Mac. Off until you turn it on.
- **Your look.** Five themes, each light and dark.
- **Kept in your iCloud, if you want.** Words, settings, numbers, history and the text of meetings come back on a new Mac, and stay the same on all your Macs. Sound never goes there. Off until you turn it on.
- **Private.** No Ehki account, no analytics, no server of ours.

> **[Download Ehki for Mac](https://github.com/obadasemary/Ehki/releases/latest)**. First version. It needs an Apple silicon Mac with macOS 15 or later.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/home-en-dark.png">
  <img src="docs/images/home-en.png" alt="Ehki's Home page, with today's dictations">
</picture>

## Install

1. Download `Ehki-0.1.0.dmg` from the [latest release](https://github.com/obadasemary/Ehki/releases/latest), open it, and drag Ehki to Applications.
2. Open Ehki and allow two things: **Microphone**, to hear you, and **Accessibility**, to notice your key and write for you.

Apple checked this copy, and Ehki offers new versions by itself.

### Build it yourself

You need Xcode 26 and [Rust](https://rustup.rs).

```
git clone https://github.com/obadasemary/Ehki.git
cd Ehki
make engines    # once: builds TinyASR, downloads llama.cpp and transcribe.cpp, checks them
make install    # builds Ehki and puts it in /Applications
```

Without a Developer ID certificate, macOS asks for both permissions again after every build. If you have one, use `EHKI_TEAM=<your team ID> make install`.

## Use it

| To | Do this |
| --- | --- |
| Dictate | Hold **Option**, speak, release |
| Dictate without holding | Press **Option** twice, speak, press it once to stop |
| Cancel | **Esc** |
| Change the keys | Settings, then **Add keys…** |
| Keep Ehki out of the Dock | Settings, then **Hide from the Dock** |
| Write in English | Settings, **Continue with ChatGPT** (or **Connect…** or **Download** on another translator), then **Write in English**. Switch back any time from the menu or Home |
| Fix a word | Home or History, then **Fix a word** |

One dictation can be up to 5 minutes.

**Numbers** shows the time you saved, and the words you wrote each day and in each app. It is counted on your Mac and never sent.

![The Numbers page, with sample numbers](docs/images/numbers-en.png)

## Choose who listens

Three models can turn your voice into text. All of them run on your Mac, and you can switch at any time.

| | TinyASR | QwenCleo | Cohere 2B |
| --- | --- | --- | --- |
| Best for | Speed, mostly Arabic | Lines full of English terms | **Everyday Arabic and English mixed** |
| Download | None, built in | 2.5 GB | 2.35 GB |
| Punctuation | Yes | No | Yes |
| English inside Arabic | Known words only, from the word list | By itself | By itself |
| Memory while working | Small | About 3 GB | About 2.6 GB |

![Listeners and translators in Settings](docs/images/settings-en.png)

On 150 public clips of mixed speech, Cohere 2B got 22% of words wrong and TinyASR 37%. In everyday speech, Cohere 2B wrote 84% of English words in English letters and QwenCleo 70%. In lines chosen for being hard, QwenCleo led, 77% to 66%. [All the measurements](docs/research/2027-01-01-listener-check.md), including what failed.

**Known limits:** very short answers, such as a single "no", are often missed when the language is detected each time. A long English sentence followed by Arabic can lose one of the two.

## Privacy

- The sound of a dictation is never saved to a file or sent. The last one stays in memory until the next, or 5 minutes, for Undo and Retry.
- A meeting is recorded only when you start it. Its sound is saved on your Mac, encrypted and left out of Time Machine, and is deleted 7 days after the transcript is ready. It is never sent. Notes are off until you choose who writes them; then the text of the transcript goes to that account.
- History keeps only text and how long it took, encrypted on your Mac. You can turn it off. Text written in a password field is never kept.
- The network is used to download QwenCleo, Cohere 2B or Gemma 4 when you ask for it, and to check GitHub for a new version once a day. You can turn that check off.
- If you connected Claude Code or Antigravity, opening that part of Settings asks the tool's download page for the newest version, at most once a day. Nothing about you is sent, and it is updated only when you press **Update**.
- If you connect ChatGPT and turn on **Write in English**, the text of each dictation that has Arabic in it is sent to OpenAI under your own account, and Ehki asks OpenAI not to store it. Sound is never sent, and neither is text for a password field. The sign-in is kept in your Keychain, and **Disconnect** removes it.
- In the official release you can keep a copy in your own iCloud: words, settings and numbers, and separately your history and the text of your meetings. All are off until you turn them on, and history and meetings are sealed with a key from your iCloud Keychain before they leave your Mac. [How it works](docs/icloud.md).

## Write in English

You can also connect Claude Code, Antigravity, or your own Claude or Gemini API key. Ehki first shows what each company's rules say, because they are less clear than OpenAI's. You can connect several and choose one; text goes only to that one. [How each works](docs/how-it-works.md#the-other-translators).

**Translate on this Mac** downloads Gemma 4 12B, a free model by Google. It needs no account, and nothing leaves your Mac. It takes 7 GB of disk and about 8 GB of memory while in use, and may be slow on a Mac with less than 24 GB, which is an estimate. In [our test](docs/research/2027-01-02-local-translation.md) it kept the meaning of 93 of 100 lines. Numbers said as words are its weak point.

Listening always happens on your Mac; with the others, only the text goes out. If the translator is slow, offline or over its limit, what you said is written as you said it, and the pill tells you why. History keeps both what was heard and what was written.

ChatGPT uses OpenAI's [ChatGPT plan usage for open-source apps](https://developers.openai.com/siwc/token-sharing-open-source), which is a preview and may change. It counts toward your plan's limits. You choose the model and how long it thinks. The lowest level is the default, because it is the fastest and uses the least.

## Meetings (a trial)

Ehki can record a call on your Mac, you and the others as two tracks, and write the full transcript with Cohere 2B after it ends. It can then write a summary, decisions, tasks and open questions, with Gemma 4 on your Mac or an account you choose. Each point opens the line it came from.

![The notes of a sample meeting](docs/images/meeting-en.png)

It can miss short replies, can write a word nobody said, and is weakest when Arabic and English are mixed. Headphones work best: without them Ehki tries to take the others' voices out of your microphone after the call, which is [tested only on made calls](docs/research/2027-01-02-echo.md). Tell the others before you record. [How it works](docs/how-it-works.md#meetings).

## What is next

Better meetings, and more choices for translation. Follow the [Roadmap](https://github.com/obadasemary/Ehki/issues/12).

## Licence and credits

Ehki is under the [MIT licence](LICENSE). It is built on [TinyASR](https://github.com/dkaraush/tinyasr), [QwenCleo-ASR](https://huggingface.co/mohammedaly22/QwenCleo-ASR) by Mohammed Aly, itself built on [Qwen3-ASR](https://huggingface.co/Qwen/Qwen3-ASR-1.7B), [Cohere Transcribe 2](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) by Cohere, [Gemma 4](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) by Google, [llama.cpp](https://github.com/ggml-org/llama.cpp), [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp), [Sparkle](https://github.com/sparkle-project/Sparkle) and [Silero VAD](https://github.com/snakers4/silero-vad). Everyone's work and licences are in [THIRD-PARTY.md](THIRD-PARTY.md).
