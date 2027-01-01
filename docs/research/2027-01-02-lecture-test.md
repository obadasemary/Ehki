# Can Ehki listen to something two hours long?

2 January 2027. Ehki as of commit `e9b43e6`. Task: [#29](https://github.com/obadasemary/Ehki/issues/29).

| A two-hour meeting | Answer |
| --- | --- |
| **In English** | **Yes.** Cohere wrote a 2:01 lecture from start to end with 1.9% of the words wrong or missing |
| **In Arabic** | **Yes, for reading and following.** Cohere wrote a 2:00 talk in Egyptian from start to end. Single words are wrong here and there, mostly names and rare words. There is no exact error figure, because no human transcript exists |
| **In both** | **Not yet.** Most of it is right, but a short turn in the other language can vanish with no warning. One change to how the sound is cut fixed almost all of this in a first try |

**Use Cohere 2B.** It did not get worse towards the end, its memory did not grow with the length, and it keeps up with live speech.

This tests the listening only. The sound came from files. Capturing the sound of a call is [#5](https://github.com/obadasemary/Ehki/issues/5), and a real meeting adds people talking over each other, which was hardly tested here.

## The biggest problems, and how to fix each

| | Problem | Seen | Fix |
| --- | --- | --- | --- |
| 1 | **A short turn in the other language disappears.** Cohere writes one language for most pieces. When a piece of up to 30 s holds both, the shorter one is often left out, and the piece is still marked as certain | 2 of 27 switches lost the whole turn, and others lost part. It also happened for real in the Arabic talk, at 0:01:47 | Pieces of 12 s at most in meetings, together with the fix for problem 3. See [the first try](#a-first-try-at-the-fixes) |
| 2 | **An invented sentence at a switch.** Over about 4 s of Arabic it wrote "they call you, uh, I'm a man of the world" | Once in 27 switches | Same change. The sentence was gone |
| 3 | **The strict voice rule removed a real person.** The rule that stops invented words drops a piece when the voice check never reaches 0.94. A far speaker reached 0.91 | 5.7 s, once, in the mixed file. In the original talk the same words were kept, because they shared a piece with louder speech. **Shorter pieces make this worse** | Keep the piece and mark it as unsure, instead of dropping it |
| 4 | **Sound from a loudspeaker is skipped.** The voice check did not take a TV clip played in the room for speech | 19 s at 1:38:55 in the English lecture. Cohere writes it well when given the sound | Show "sound not written" with its time when a loud stretch is skipped |
| 5 | **TinyASR, as Ehki runs it, chooses one language for the whole recording.** In the mixed file it chose English and lost every Arabic word | All 14 Arabic turns | Do not use it this way for a meeting that may mix languages |

## What was played

| | What | Length | Licence |
| --- | --- | --- | --- |
| English | [MIT 15.S21, Nuts and Bolts of Business Plans, January 2014](https://archive.org/details/MIT15.S21IAP14), session 1. **Two parts joined**: one evening that MIT published in two files. Teacher, guests, audience questions, laughter, applause, a video clip | 2:00:59 | CC BY-NC-SA 3.0, MIT OpenCourseWare |
| Arabic | [Khaled Fahmy on archives, Cairo, 7 November 2010](https://archive.org/details/Khaled-Fahmy_about_Archives_2010-11-07). One recording, everyday Egyptian, host and audience questions. Its first 30 minutes come from another recorder | 2:00:16 | CC BY 3.0, Hammouda Ahya Fadel, Lina Attalah, Ahmed Gharbeia |
| Mixed | Made from the two above: 28 turns of 6 s to 4 min, Arabic and English in turn. Half the switches have no pause, half have 2 s of near silence | 0:28:14 | As above |
| Extra | [EgyGeeks, pilot episode](https://archive.org/details/Egygeeks1-Pilot). Three hosts, Egyptian full of English technical words | 0:56:50 | CC BY-NC 3.0 |

No language was given to any listener. Cohere ran through Ehki's own code. TinyASR ran in two ways: **whole**, as Ehki runs it, and **in pieces**, given the same pieces as Cohere.

## English, against the human transcript

19,617 words. Spelling of numbers and short forms was evened out first.

| | Wrong word | Missing | Wrong or missing | Extra words | Usual total |
| --- | --- | --- | --- | --- | --- |
| **Cohere** | 239 | 137 | **1.9%** | 1,051 | 7.3% |
| TinyASR whole | 372 | 204 | 2.9% | 426 | 5.1% |
| TinyASR in pieces | 396 | 253 | 3.3% | 596 | 6.3% |

**Why the usual total puts TinyASR first:** MIT's transcript is tidied. Words such as "you know" and "okay", and repeated words, were taken out. Cohere writes what was said, so these count against it. With common fillers and repeats removed from both sides, the totals are 5.5% for Cohere and 5.0% for TinyASR whole. What is left over is still mostly small words. For a meeting, wrong and missing words matter more, and there Cohere is better.

**Towards the end:** no fall. Total errors for each 10 minutes:

| From minute | 0 | 10 | 20 | 30 | 40 | 50 | 60 | 70 | 80 | 90 | 100 | 110 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Cohere | 7% | 9% | 8% | 7% | 9% | 9% | 3% | 4% | 8% | 10% | 8% | 6% |
| TinyASR whole | 5% | 6% | 6% | 4% | 7% | 6% | 3% | 3% | 5% | 6% | 6% | 3% |

**Missing stretches:** one of 10 words or more, the video clip at 1:38:55. TinyASR whole did write it.
**Invented or repeated text:** none found around laughter, applause or questions. **Wrong language:** none.

## Arabic, by reading random minutes

No human transcript exists, so 36 minutes were chosen by a fixed random seed before reading anything, spread evenly: 24 from the talk, 12 from the podcast.

**How they were judged:** the texts of Cohere, TinyASR, QwenCleo and Whisper large-v3-turbo were put side by side and read for sense, gaps, repeats and wrong language. **The judge was an AI that cannot hear the sound.** This finds broken text. It can miss a wrong word that still makes sense, so it is not an accuracy figure. The minutes are listed below so that a person can check them by ear.

| | What the 36 minutes show |
| --- | --- |
| **Cohere** | 35 of 36 follow the talk throughout. One, the first, lost about 9 s (problem 1). Wrong words are isolated: "أشرفية" for "أرشيفية", "السلوك" for "السوق". English words usually stay in English letters |
| TinyASR whole | Readable, with clearly more wrong words, and some phrases broken. English is written in Arabic letters: "بي اتش بي" for PHP |
| QwenCleo | The weakest. At 1:52 it got stuck and wrote "مش" hundreds of times. Not worth adding |

| Also checked | Cohere | TinyASR |
| --- | --- | --- |
| Towards the end | Later minutes read no worse than early ones. The first half hour, from the other recorder, is slightly worse in names | Same |
| Missing stretches | The Arabic sentence at 0:01:47. Everything else the voice check skipped was 7 s or less, apart from the last 26 s of the file, and Cohere heard almost nothing there when asked | Whole: the English sentence at 0:01:56 |
| Invented or repeated | None certain with the voice check on. One short phrase at a break, 1:12:55, is doubtful. Given the skipped stretches directly, it invented a few short phrases, some in other languages, so the voice check is needed. It also clipped two real words at 1:12:58 | None found whole |
| Wrong language | Only the real English sentence is in English | Whole: none. In pieces: 3 Arabic pieces became English nonsense |

**Minutes read.** Talk: 0:00:55, 0:05:13, 0:10:25, 0:18:31, 0:22:13, 0:28:17, 0:31:14, 0:35:16, 0:43:31, 0:47:00, 0:51:59, 0:56:59, 1:00:43, 1:05:39, 1:11:59, 1:18:04, 1:23:11, 1:29:03, 1:34:00, 1:37:36, 1:43:26, 1:46:18, 1:52:33, 1:57:56. Podcast: 0:01:34, 0:06:55, 0:10:56, 0:17:21, 0:22:38, 0:26:49, 0:30:44, 0:35:28, 0:38:04, 0:44:55, 0:47:36, 0:54:03.

## Switching language

Each turn was first heard alone, then in the mixed file. The table shows the share of words that survived. It measures what switching costs, not accuracy.

| | All words | First 8 after a switch | Last 8 before a switch | The rest |
| --- | --- | --- | --- | --- |
| **Cohere** | **95%** | 76% | 85% | 96% |
| TinyASR in pieces | 91% | 68% | 76% | 94% |
| TinyASR whole | 60% | | | |

**How fast does it notice?** It depends on where the cut falls:

- **A new piece starts at the switch:** at once, with the first word.
- **The piece covers the switch:** sometimes both languages are written well (0:19:14, 0:23:06, 0:24:07). Sometimes the new language appears only at the next piece. The longest loss was 12 s, a whole turn.

### A first try at the fixes

| | Words kept | Turns with less than half kept | Invented sentence |
| --- | --- | --- | --- |
| Today | 94.5% | 3 | Yes |
| Without the 0.94 rule | 94.7% | 2 | Yes |
| **Pieces of 12 s at most**, also without the rule | **96.6%** | **0** | **No** |
| Pieces of 12 s at most, with the rule | 96.4% | 1 | No |
| Cut where TinyASR's detector hears a change, also without the rule | 97.5% | 1 | No, but two new false English phrases, one here and one in the Arabic talk |

"Words kept" here includes the turn that the 0.94 rule removes, so it differs slightly from the table above.

**Pieces of 12 s is the one to build first.** It also brought back the real lost sentence at 0:01:47, which cutting by language did not. On 15 minutes of each lecture it cost little: English errors went from 7.4% to 7.6%, and 5.2% of the Arabic words came out differently, for better or worse.

**The two changes belong together.** With 12 s pieces, the 0.94 rule would drop real speech in four places across the four files: 1:39:42 in the English lecture, 1:41:44 and 1:52:46 in the Arabic talk (the last is 6.6 s of a question from the audience), and the one in the mixed file. With today's longer pieces it drops only that last one.

**This is a lead, not proof.** It was tried on the same file that showed the problem. Dropping the 0.94 rule can also bring back the invented words it was made to stop: noise and music clips were not run again. Both need a test on new audio before they ship.

## Speed, memory and heat

Apple M4 Pro with 48 GB, in normal use with other builds running. Each two-hour file was run twice, the second time under lighter load, with identical text.

| Two-hour file | Cohere | TinyASR whole |
| --- | --- | --- |
| English, first and second run | 238 s, 238 s | 102 s, 98 s |
| Arabic, first and second run | 311 s, 214 s | 129 s, 110 s |
| Memory early, end, highest: English | 278, 286, 297 MB | 1,137, 850, 1,144 MB |
| Memory end, highest: Arabic | 257, 303 MB | 863, 1,273 MB |

- **The memory figures do not cover the same things.** TinyASR's include the whole recording held in memory by the test tool, about 460 MB. Cohere's cover only the process that listens, not the app that holds the sound. So do not compare the two; look at whether each one grows.
- Cohere's times come from a test build, so the released app should be faster. Cohere also keeps its 2.35 GB model open from disk, which is not in the memory figures.
- **Heat:** macOS gave no heat or performance warning. Temperature itself was not measured.

**At real speaking speed:** the mixed file was fed second by second, 28 minutes to Cohere and 16 to TinyASR in pieces. This was a stand-in for the app's live path, with the same cutting rules.

| | Cohere | TinyASR |
| --- | --- | --- |
| Time to write a piece: middle, longest | 0.6 s, 2.2 s | 0.5 s, 1.5 s |
| Text after the end of a piece: middle, longest | 3.4 s, 12.0 s | 3.1 s, 10.2 s |
| Share of the time spent working | 3% | 2% |

It never fell behind, even when the Mac was very busy, and Cohere's text was 99.9% the same as in one go. Most of the wait is for the pause that closes a piece. A word at the start of a 30 s piece can therefore take more than half a minute to appear. Pieces of 12 s would shorten that too.

## Does this change the hold on meetings?

It gives good evidence on length: two hours is not a problem. It does not settle the cut that stops invented words. In about five and a half hours of sound, 28 minutes of it reused, that rule removed one piece, and it was real speech. That is a single case, but with the shorter pieces that mixed meetings need there would be four. So settle the rule and the piece length together, then confirm them on new audio.

## Not tested

- The sound of a real call, a far microphone, or several people talking at once.
- Who is speaking.
- An accuracy figure for the Arabic. That needs a person to listen to some of the minutes above.

## How to repeat it

Audio, models and full texts stay in `.work/lectures/`, which is not in the repository.

1. Run `make engines`, then `swift build --build-tests`. Install Cohere from Ehki's settings. Build `tools/listener-check/tinyasr.c` as `.work/lectures/bin/tinyasr`.
2. Download the files above. Convert them to 16 kHz mono WAV as `.work/lectures/audio/english.wav`, `arabic.wav` and `podcast.wav`. Keep MIT's two parts and their SRT files in `.work/lectures/source/en/` as `S1P1` and `S1P2`.
3. Run these from the top folder in bash, one at a time. `others.sh` also needs QwenCleo installed and `mlx-community/whisper-large-v3-turbo` already downloaded into `.work/lectures/hf`:

```sh
cd tools/lecture-test
python3 splice.py
./cohere.sh english arabic podcast mixed blocks
./cut.sh english arabic podcast mixed
./tinyasr.sh whole english arabic podcast mixed
./tinyasr.sh pieces english arabic podcast mixed
./tinyasr.sh clips blocks
WITH="uv run --with rapidfuzz --with whisper-normalizer python"
$WITH score.py cohere tiny-whole tiny-pieces
$WITH switches.py cohere tiny-whole tiny-pieces
python3 dropped.py english arabic podcast
python3 minutes.py && ./others.sh && python3 sheet.py 0 36
python3 paced.py cohere mixed 0 99999 ../../.work/lectures/out/paced.cohere.jsonl
python3 paced.py tiny mixed 0 960 ../../.work/lectures/out/paced.tiny.jsonl
$WITH remedies.py mixed 0 99999
$WITH remedies.py english 3000 3900
$WITH remedies.py arabic 3000 3900
$WITH harm.py
python3 texts.py
```
