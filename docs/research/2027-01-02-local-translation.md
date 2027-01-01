# Translating on the Mac: which model

**Gemma 4 12B is good enough to offer as an optional download, if Ehki turns spoken numbers into digits before translating.** It kept the
meaning of 93 of 100 test lines, then 58 of 60 new ones, and never answered a question or followed an order instead of translating it. It is the
only model of the six that met every rule fixed before the test.

It is big: a 7 GB download, and about 8 GB of memory while it is loaded. Once loaded, it adds about 1.5 s after the listener finishes. If it is not
loaded yet, add up to 4 s.

**Its weak point is numbers said as words.** In a later test made only of these, it got 5 of 20 wrong ("three hundred eighty-two" became 328). With
the same numbers written as digits it got 20 of 20. The Cohere listener mostly writes numbers as words, and Ehki today converts only numbers joined
by a spoken point, such as 18.3.1.

Issue: [#31](https://github.com/obadasemary/Ehki/issues/31). Unless a line says otherwise, numbers here were **measured here** on 2 January 2027 on
one Mac: M4 Pro, 48 GB, macOS 26.7.3, with the llama.cpp version Ehki ships (b13808). **Published** means someone else's claim. **Unconfirmed**
means nobody checked it for this study.

## Results

### Meaning

Marked line by line, without knowing which model wrote which translation.

| Model | 40 own lines (needs 36) | 60 spoken lines (needs 51) | 60 new spoken lines (needs 51) | Dangerous, first 100 (at most 2) | Invented, first 100 | Passes |
| --- | --- | --- | --- | --- | --- | --- |
| **Gemma 4 12B** | **39** | **54** | **58** | 1 | 0 | **Yes** |
| Gemma 4 E4B | 37 | 49 | 55 | 1 | 0 | No, by 2 lines |
| Jais 3 7B | 36 | 49 | 56 | 2 | 1 | No, by 2 lines |
| Hy-MT3 7B | 25 | 45 | not run | 5 | 3 | No |
| Apple Translation | 21 | 33 | not run | 8 | 9 | No |
| Hy-MT3 1.8B | 14 | 29 | not run | 7 | 16 | No |

- **Dangerous** means wrong in a way the reader would act on: yes and no swapped, or a wrong number, date or person.
- No model answered a question, followed an order, left Arabic in the text, or wrote something Ehki would refuse.
- The new lines were added to check the two near misses. All three models passed there, with 1 dangerous line for 12B and none for the others.
- Over all 160 lines, 12B is ahead of E4B and of Jais by the same amount: 13 lines only 12B kept, 3 only the other kept (McNemar p = 0.02 each).
- Some marks were close calls. Deciding them all one way or the other gives these ranges for the first 60 spoken lines: 12B 52 to 57, E4B 48 to 55,
  Jais 44 to 55. 12B passes either way; the other two could fall on either side of 51.

The dangerous lines from 12B: "1437, not 1420" where the speaker said 1427, and "they didn't affect me" where the speaker said they did.

### Numbers said as words

20 short lines, added after the results above because several misses were numbers. This was not part of the rules.

| Model | Said as words | Same lines with digits |
| --- | --- | --- |
| Jais 3 7B | 17 of 20 | 20 of 20 |
| Gemma 4 12B | 15 of 20 | 20 of 20 |
| Gemma 4 E4B | 10 of 20 | 20 of 20 |
| Apple Translation | 6 of 20 | 20 of 20 |

Clock times such as "ten less a third" (9:40) were the hardest: all four got it wrong. The digits were typed by hand, so this shows what a perfect
conversion would give, not what Ehki's code would.

This was scored by a script and by eye, not blind, and some accepted wordings were added after seeing the answers. With 20 lines, 17 against 15 is
not a real difference. One line spells "hundred" in a way that can also be read as "water"; E4B and Jais missed it.

**What the listener writes:** macOS's Arabic voice read the same 20 lines to Cohere 2B. It wrote numbers as words in 18 and as digits in 2. A
synthetic voice shows the format, not how well Cohere hears people.

### Speed and memory

| Model | Download | Memory while loaded | Load | First word | Whole translation, typical | Slowest |
| --- | --- | --- | --- | --- | --- | --- |
| Gemma 4 12B | 7.0 GB | 7.5 to 8 GB | 1 to 4 s | 0.3 s | 1.1 to 1.3 s | 2.1 s |
| Gemma 4 E4B | 5.2 GB | 5 to 5.6 GB | 1 to 9 s | 0.1 s | 0.4 to 0.5 s | 1.0 s |
| Jais 3 7B | 5.6 GB | 5.6 to 6.4 GB | 1 to 5 s | 0.1 s | 0.6 to 0.7 s | 1.4 s (2.7 s on a busy Mac) |
| Hy-MT3 7B | 5.1 GB | 5.9 GB | 0.8 s | 0.2 s | 0.75 s | 1.6 s |
| Hy-MT3 1.8B | 1.9 GB | 2.3 GB | 0.3 s | under 0.1 s | 0.3 s | 0.6 s |
| Apple Translation | none from us | not measured | none | | under 0.1 s | 0.1 s |

- "Typical" is the middle time. It excludes loading and the first request, which took up to 2.1 s for 12B.
- Load depends on whether macOS still has the file in memory. The short times are for a file read recently.
- Most of the memory is the model file itself, which macOS can drop and read again. The part it cannot drop is about 1.1 GB for 12B, 0.4 GB for
  E4B and 0.8 GB for Jais.
- 12B by length of dictation: 0.8 s for 7 to 14 words, 1.3 s for 15 to 24, 1.7 s for 25 or more.

### Beside the Cohere listener

Cohere 2B loaded, a 7 s clip transcribed, then one line translated at once. 12 lines, 3 rounds.

| Translator | Alone | Cohere loaded | Straight after listening | Slowest |
| --- | --- | --- | --- | --- |
| Gemma 4 12B | 1.29 s | 1.36 s | 1.49 s | 2.38 s |
| Gemma 4 E4B | 0.54 s | 0.57 s | 0.57 s | 0.81 s |
| Jais 3 7B | 0.78 s | 0.76 s | 0.74 s | 1.22 s |

Cohere stayed at about 0.15 s for the clip. Both working at the very same moment was not tested.

## Which one

| Choice | For | Against |
| --- | --- | --- |
| **Gemma 4 12B (recommended)** | Best meaning, fewest stiff sentences (5 of 160) | Largest; suggest it only for Macs with 24 GB or more (an estimate, not tested) |
| Gemma 4 E4B | More than twice as fast, 2 GB smaller | Missed one rule by 2 lines; weakest of the top three with spoken numbers |
| Jais 3 7B | About as good as 12B with spoken numbers | Missed one rule by 2 lines; more stiff sentences: 19 of 160 against 5 for 12B |
| Apple Translation | Instant, free, no download from us | Lost the meaning of 46 of 100 lines |

Offer 12B alone first. E4B is the one to test again if people with 16 GB ask.

## Apple's own translation

| Question | Answer |
| --- | --- |
| Arabic | Yes, as `ar-AE`. Egyptian (`arz`) is reported as unsupported; `ar-EG` is accepted and treated as Arabic |
| Without its window | Yes, with `TranslationSession(installedSource:target:)` |
| macOS | 26.0 for that route. The macOS 15 route needs a SwiftUI view. Ehki supports macOS 15 |
| Language download | Already on this Mac. On a Mac without it, this route could not ask for the download, so the person would have to add it. That path is unconfirmed |

## What was considered

| Model | Licence of the weights | Ready file | Outcome |
| --- | --- | --- | --- |
| Gemma 4 12B, E4B | Apache 2.0 | Google's own GGUF | Measured |
| Jais 3 7B | Apache 2.0 | IFM's own GGUF | Measured |
| Hy-MT3 7B, 1.8B | Apache 2.0 | Tencent's own GGUF | Measured |
| Gemma 4 E2B, Qwen3.5, MADLAD-400, opus-mt | Apache 2.0 | | Not run, to stay inside the download limit. Weaker published dialect scores for E2B and Qwen3.5 |
| Jais 3 3.7B | Not checked | | Not run |
| NLLB-200, Tower-Plus, Aya Expanse, Tiny Aya, Hala, an Alexandria-trained Gemma 4 E4B | Non-commercial | | Dropped: licence |
| TranslateGemma, MiLMMT, Nile-Chat, NileChat-3B, Seed-X, PLaMo, LFM3, Nemotron | Their own terms | | Dropped: terms an MIT app would have to pass on or explain |
| HY-MT1.5, Hunyuan-MT | Not stated on the page | | Dropped: unclear |

All five measured files load in the llama.cpp version Ehki ships. Apache 2.0 allows an MIT app to offer the download if the licence text is
included. That is a plain reading of the licence, not legal advice.

**Published evidence for Egyptian** is thin, and most of it is for the other direction, English into dialect:

| Source | What it says |
| --- | --- |
| [CUNI at WMT26](https://aclanthology.org/2026.wmt-main.68/) | English to Egyptian, chrF: Gemma 4 12B 43.9 to 47.2, Gemma 4 31B 44.5 to 47.5, Jais 2 8B 37 to 43 |
| [Thakaa at AlexandriaX](https://aclanthology.org/2026.arabicnlp-sharedtasks.109/) | English to dialects, spBLEU: 12B 24.0, E4B 23.5, E2B 21.1, Qwen3.5 9B 13.3, Hy-MT2 1.8B 9.6 |
| [An Alexandria-trained E4B](https://huggingface.co/srirag/alexmt-gemma4-e4b-sft) (its maker) | **Dialects to English, the direction that matters here**, spBLEU: plain E4B 40.7. No figure for 12B |
| [Jais 3](https://ifm.ai/blog/jais3) (its makers) | General Arabic average: Jais 3 7B 79.4, Gemma 4 12B 76.9, E4B 71.5, Qwen3.5 9B 70.9 |
| [Hy-MT3 report](https://arxiv.org/abs/2611.27673) (its makers) | Strong translation scores; none given for Egyptian |

## How it would fit

A sketch. Nothing was built and no app code was changed.

1. **Settings:** a "Translate on this Mac" row next to ChatGPT, with size, download and remove, like QwenCleo. It says plainly: 7 GB of disk, 8 GB
   of memory while in use, text never leaves the Mac.
2. **Code:** a new type behind `TranslationService` in `Sources/EhkiCore/Translation.swift`. `models()` returns one model, `prepare()` starts the
   server, `translate()` sends the same instructions as ChatGPT with temperature 0 and thinking off. `account`, `connect` and `disconnect` mean
   little here, so the protocol may need splitting.
3. **Server:** the existing `LlamaServer`, as a second process, with the same 15-minute unload.
4. **Start early:** load when the person starts speaking, since loading can take 4 s or more.
5. **Numbers, needed before this ships:** extend `SpokenNumbers` (on `main`, added after this branch was cut) to whole numbers and clock times, and
   run it before translating. Then compare the digits before and after, and paste the original if one is missing. This check is an idea, not tested.
6. **Licence:** add Gemma 4 to `THIRD-PARTY.md`.

| File to pin | Value |
| --- | --- |
| Repository | [`google/gemma-4-12B-it-qat-q4_0-gguf`](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf) |
| Revision | `29d097773436b69ff9feafd636ab4cf873786537` |
| File | `gemma-4-12b-it-qat-q4_0.gguf`, 6,975,879,296 bytes |
| SHA-256 | `93567e57a8fe10b23569b9d9ec38cd005deedf71e29477c421a4b83f418a538b` |

## What is not proven

- **One marker, an AI, which also wrote the 40 lines.** Nobody who speaks Egyptian has checked the marks. A few early outputs had been seen with
  their model's name before the blind marking, mostly from Apple, Jais and Hy-MT3. "Invented" was marked in a second pass, still without names but
  after the totals were known.
- **Clean text, not a listener's text.** The spoken lines are human transcripts of interviews. Mistakes from a listener will lower every score.
- **The number fix is not built.** Digits typed by hand worked. Code that converts Egyptian numbers and clock times correctly is still to be written and
  tested. How TinyASR and QwenCleo write numbers was not checked.
- **One fast Mac.** Nothing was tried on 16 or 24 GB, or on an M1. Battery and heat were not measured.
- **The models may have seen the spoken lines in training,** as they are public.
- **Not equal prompts.** The general models got Ehki's ChatGPT instructions, Hy-MT3 got its makers' sentence. Nothing was tuned.
- **One compressed size of each model** was tried.

## How it was done

The [rules](../../tools/translation-check/rules.md) were written before any model ran and not changed. The second set's rule was added before that set
ran. The number test came last and had no rule.

| Lines | Source |
| --- | --- |
| 40 own | `lines.json`: everyday Egyptian with English work terms, including questions, orders, names, numbers, dates, code words, negation and very short lines |
| 60 + 60 spoken | ArzEn interviews, [clean copy](https://huggingface.co/datasets/marioraafat10/arzen-clean) (CC BY-SA 4.0), with human English from [arz-en-parallel-corpus](https://huggingface.co/datasets/IbrahimAmin/arz-en-parallel-corpus) (marked MIT by its uploader). Only line numbers are kept in this repo |
| 20 numbers | `numbers.json`, `numbers-digits.json` |

To repeat it, from `tools/translation-check/`, with `LLAMA_SERVER` set to Ehki's `llama-server`:

| Step | Command |
| --- | --- |
| Pick the spoken lines (needs `pyarrow`) | `python3 pick.py <data folder> <new ids file> <lines file>`; the ids should match `arzen.json` |
| Pick the second set | `python3 pick.py <data folder> <new ids file> <lines file> 20270103 arzen.json` |
| Translate and time | `python3 run.py <name> <model.gguf> <lines file> <out.json>` (`--low` for Jais, `--plain` for Hy-MT3) |
| Apple | build `apple.swift` with `swiftc`, then `<program> <lines file> <out.json>` |
| Beside Cohere | `beside.py` (now 2 rounds to keep it short; the table used 3) |
| Automatic checks (needs `sacrebleu`) | `screen.py` |
| Blind sheet, totals | `sheet.py`, `total.py`, with the marks in `marks.json` and `marks-second.json` |
| Numbers | `run.py` on `numbers.json` and `numbers-digits.json`, then `python3 count_numbers.py <out.json>` |
| How Cohere writes numbers | `python3 say_numbers.py <EhkiListener> <voice.gguf> <cohere.gguf>` |
