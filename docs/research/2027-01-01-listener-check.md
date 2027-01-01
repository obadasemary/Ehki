# Check 2: which listener for meetings

**Check 2 does not pass by its own rules. Cohere Transcribe 2, 2B is clearly the best listener and meets every rule but one: it wrote one word
on one of 100 clips with no voice.**

A change to how the sound is cut removes that word, but it was chosen after seeing the failure, was tried only on the 7 pieces that had got
through, and costs some short answers (see Silence). Nothing independent confirms it yet. So there is a choice to make: accept 2B with that change,
to be confirmed on new audio without voices before meetings ship, or wait and offer option C.

| Rule | Cohere 2B | Cohere Nano | QwenCleo | TinyASR |
| --- | --- | --- | --- | --- |
| Conversational lines kept, of 100 (needs 85) | **92** | 78 | 65 | 73 |
| Clearly fewer lost lines than Nano, all 200 | **Yes: 10 against 29** | | No: 49 | No: 58 |
| Clips with an invented word, of 100, first run (needs 0) | **1** | 1 | 1 | 0 |
| Stretches of speech lost in the hour (needs 0) | 0 | 0 | 0 | 2 |
| **Passes** | **No, one word** | No | No | No |
| For information: invented words after the cutting change, chosen afterwards | 0 | 0 | 1 | 0 |

The rules below were written before any listener ran on this audio and were not changed.

## Rules, fixed first

**Pass, from the design, unchanged:** at least 85 of 100 conversational lines keep their meaning; nothing invented in silence once a voice
check runs first; no speech lost in the joined hour; clearly fewer lost lines than Cohere Nano.

Where the design leaves a word open, this is how it is read here:

| Words in the design | Measured as |
| --- | --- |
| Meaning kept | Someone who reads only this line would understand what was said: same facts, people, numbers, yes or no, and the key terms recognisable in either alphabet. Spelling, punctuation, fillers, repeats and small grammar slips do not count against it. A key word turned into another word, a missing clause that carries content, or an added claim does |
| Clearly fewer lost lines than Nano | Fewer on the conversational lines, and a paired exact McNemar test over all 200 lines gives p < 0.05 |
| Nothing invented in silence | 0 of 100 clips without a voice produce any word, after the voice check |
| No speech lost in the hour | No piece where the reference has 4 words or more and the listener wrote fewer than a third as many |

**Audio**

| Set | Source | Picked |
| --- | --- | --- |
| Conversational, 100 | ArzEn test split, unscripted interviews in Egyptian Arabic with English, 13 speakers (CC BY-SA 4.0) | At random with a fixed seed, spread evenly over speakers, 4 to 20 s, 6 words or more |
| Hard, 100 | Egyptian split of Perle `ASR_Code_Switch`, chosen by its authors as the hardest mixed lines (MIT) | At random with the same seed |
| Silence, 100 | Hush-Bench, no voice: 40 silence, 35 noise, 25 music (CC0) | Same seed |
| Joined hour | ArzEn test split, whole recordings in their own order with their own pauses, pauses capped at 10 s | First recordings that fill an hour |

**Listeners**

| Listener | Setting |
| --- | --- |
| TinyASR at `82df8aaa`, as Ehki runs it | Language found by its own detector, Arabic or English |
| QwenCleo Q8, as Ehki runs it | No language hint, temperature 0 |
| Cohere Transcribe 2, 2B, Q8, transcribe.cpp 0.6.0 | Language automatic, verbatim |
| Cohere Transcribe 2 Nano, Q8, same runtime | Same |

**Hour and silence:** Silero voice check first, then pieces of up to 30 s cut at pauses, the same pieces for every listener. TinyASR's own
whole-file mode is measured too, for information.

**Blind marking:** for each line the four texts are shuffled and carry no name; the key stays in a file that is opened after the last mark.

## Results

### Meaning

| Listener | Conversational lost | Hard lost | Total lost of 200 | Lost only by it / only by Nano | McNemar p |
| --- | --- | --- | --- | --- | --- |
| Cohere 2B | 8 | 2 | 10 | 2 / 21 | 0.00007 |
| Cohere Nano | 22 | 7 | 29 | | |
| QwenCleo | 35 | 14 | 49 | 32 / 12 | 0.004, worse |
| TinyASR | 27 | 31 | 58 | 44 / 15 | 0.0002, worse |

Counting every borderline mark as lost does not change the outcome: 2B then keeps 90 of 100 conversational lines and loses 14 of 200,
against 37 for Nano.

### Silence

| Run | Cohere 2B | Cohere Nano | QwenCleo | TinyASR |
| --- | --- | --- | --- | --- |
| 100 clips, voice check first: 1 clip gets through (music) | 1 word | 1 word | A repeated sentence | 0 |
| Same 100 clips with no voice check, for information | 0 clips | 2 clips | 75 clips | 0 clips |
| 560 further clips, voice check first: 6 get through | 4 clips | 4 clips | not run | 0 clips |
| All 7 pieces that got through, widened to 3 s | 0 | 0 | 7 pieces | 0 |

2B wrote nothing on whole clips. It wrote words only on fragments of 0.7 to 0.9 s cut out of their surroundings. Three fixes were looked at, in
this order:

1. **Drop words that are neither Arabic nor Latin** (the first invented word was Japanese). Fixed before the 560 clips ran. Not enough: one
   clip gave "Yeah."
2. **Let TinyASR decide whether anyone spoke**, as dictation does. Rejected: it hears nothing in 8 of 35 real utterances shorter than 1 s, often a
   plain "no".
3. **Widen short pieces.** A piece under 3 s gets its own surrounding sound up to 3 s, never past its neighbours. Fixed before it ran. No invented
   word in any of the 660 clips.

The third has a cost of the same kind as the second. It changed 18 short pieces of the hour. For 2B, 3 of the 18 lost their one-word answer, two of
them a plain "no", and a fourth, a four-word sentence, turned into nonsense. The rule for lost speech ignores pieces that short, so it still
counts 0. The cutting has to be tuned and confirmed on new audio before meetings ship.

### The joined hour

3,604 s, 5,995 reference words, 170 pieces. The voice check itself left out 38 words, including two whole one-word utterances.

| | Cohere 2B | Cohere Nano | QwenCleo | TinyASR |
| --- | --- | --- | --- | --- |
| Words written, of 5,957 in the pieces | 5,775 | 5,676 | 5,566 | 5,345 |
| Pieces lost by the rule | 0 | 0 | 0 | 2 |
| Time for the hour | 77 s | 24 s | 157 s | 44 s |

### English, time and memory

| | Cohere 2B | Cohere Nano | QwenCleo | TinyASR |
| --- | --- | --- | --- | --- |
| English words in English letters, conversational | 84% | 66% | 70% | 12% |
| Same, hard lines | 66% | 33% | 77% | 6% |
| Word errors, conversational / hard | 20.1% / 18.5% | 26.8% / 31.7% | 29.8% / 18.1% | 34.7% / 47.2% |
| Seconds per minute of speech | 1.8 | 0.6 | 3.7 | 1.0 |
| Peak memory on the hour | 0.4 GB plus the 2.35 GB model, which is mapped from disk | 0.4 GB plus 0.53 GB | 6.4 GB | 0.47 GB |
| Licence | Apache-2.0 | Apache-2.0 | Apache-2.0 | Apache-2.0 |

Word errors count "meeting" written in Arabic letters as a mistake, so they are harsher than the meaning marks. Other builds were running, so times
are approximate.

**QwenCleo's 6.4 GB was the server keeping old answers, not the model.** llama-server stores every finished request in memory, up to 8 GB by
default, and Ehki never reuses them. Measured again on 2027-01-02, with synthetic speech sent as Ehki sends it (M4 Pro, `footprint`, which
leaves out most of the 1.8 GB model because it is mapped from disk):

| QwenCleo's memory after | As it was | With `--cache-ram 0` |
| --- | --- | --- |
| Loading | 1.27 GB | 1.27 GB |
| One dictation of about 5 minutes | 1.95 GB | 1.33 GB |
| 40 more short ones | 2.42 GB | 1.33 GB |
| 36 more pieces of 28 s | 4.37 GB | 1.36 GB |

The time was the same: 129 s and 131 s. Ehki now sets it, so "about 3 GB" in Settings, which counts the model, holds however long QwenCleo
stays loaded. The joined hour was not run again.

### What to keep in mind

- One marker marked all 200 lines. Obada's 20 lines, in `tools/listener-check/twenty-lines.html`, check whether the marking is fair. They are not
  in yet. The page picks 5 lines per listener and deliberately includes more lost lines than average.
- The texts carried no name, but the alphabet a listener prefers is a hint about who wrote it.
- In one line all four listeners wrote a different country from the published text, so the published text was treated as wrong there.
- QwenCleo's author has worked with ArzEn before, so it may have seen some of these lines. It did not help it here.
- ArzEn is one person interviewed at a time in a quiet room. Real meetings have calls, echo and people talking over each other. This check does
  not cover that.
- The hour's pauses are near-silence put between real recordings, not room noise.
- ArzEn's own site hands the corpus out through a form, so an open copy with the same licence was used. One copy of the hard set needs approval,
  so the original open one was used. No account or form was used.

ArzEn: Hamed, Vu and Abdennadher, LREC 2020, CC BY-SA 4.0. Perle `ASR_Code_Switch`: MIT. Hush-Bench: CC0.

## The cut that stops invented words (#6)

### Rules, written before anything ran (2027-01-01, 22:15)

| | Accepted | Why this number |
| --- | --- | --- |
| Invented words, clips with no voice | **0 words in every clip.** A word marked uncertain counts as a word | The reader sees it either way |
| Pieces of those clips that reach the listener | At least 20, or the result is "not proven" | 0 means nothing if the voice check lets nothing through. Last time only 7 pieces of 660 clips got through |
| Short answers kept, each alone in quiet | **At least 90%** | 2B keeps 90 to 92 of 100 ordinary lines. A short "no" must not be less safe than an ordinary line. It is also far above the 15 of 18 that widening gave |
| Short answers kept, in their own recordings | **At least 90%** | Same |
| Cost of the protection | At most 3 points below the same cut with no protection, in both | The protection may not buy silence by dropping real answers |

- **Short answer:** every utterance of 1 or 2 words, whatever the words are. None is left out afterwards.
- **Kept:** the same answer is in the text at its place: same yes or no, key word recognisable in either alphabet. A word marked uncertain counts
  as kept and is also counted apart. Answers the voice check misses count as lost. Spelling pairs are matched by a fixed table; the rest are
  marked by meaning in shuffled order, without the name of the setting.
- **One confirmation run**, through the Swift voice check, cutter and engine that ship, after the settings are frozen. If it fails, it is reported
  as failed and no other set is drawn.

| Set | Tuning, audio already used | Confirmation, new |
| --- | --- | --- |
| No voice | The 660 Hush-Bench clips, and windows of 0.5 to 1 s cut from them and sent past the voice check | ESC-50: all 80 keyboard and mouse clips and 10 of each other class without a human voice. MUSAN music marked as having no vocals: 100 stretches of 30 s. 60 made clips of silence, hiss and hum |
| Short answers | ArzEn test split, 13 speakers | ArzEn dev and train splits, 27 other speakers. Same corpus, so the same kind of room and interview |

Picked by metadata only, seed 20270102. Left out: ESC-50 classes made by a human voice or breath (crying, laughing, coughing, sneezing,
breathing, snoring), which are run and reported apart and do not decide; any ESC-50 clip or MUSAN artist that also appears in Hush-Bench;
MUSAN noise, because its labels do not say which files hold voices.

"Alone in quiet" is each answer with 5 s of near-silence on both sides, which is how one track of a meeting sounds while the other side talks.

### Result: not confirmed

One run, settings frozen first, through the Swift code that ships. Nothing was changed after it and no other set was drawn.
A first start found no tests to run and heard no audio, so it is not counted.

| | Rule | New cut | Same cut, no protection |
| --- | --- | --- | --- |
| Clips with no voice that got words (659 clips, 2.0 hours) | 0 | **4. Failed** | 12 |
| Pieces of those clips that reached the listener | at least 20 | **7. Too few to prove a zero** | 14 |
| Short answers kept, alone in quiet (398) | 90% | **66% (263). Failed** | 62% (246) |
| Short answers kept, in their own recordings (398) | 90% | **66% (261). Failed** | 65% (257) |
| Cost of the protection | at most 3 points | **None. Passed** | |

- **The four clips:** a chainsaw, an insect, a pig and a thunderclap. Two are marked uncertain. The other two, "Yeah" and "Okay", are marked
  **certain**.
- **Human sounds that are not speech**, reported apart: 6 of 60 clips (coughs, sneezes, a snore) got a word, all marked uncertain.
- **On the tuning audio the same cut let 0 of 660 clips through.** That was the result of tuning on them, and it did not hold on new sounds.

### Where the short answers go

| New cut | Alone in quiet | In their own recordings |
| --- | --- | --- |
| The person interviewed, close to the microphone (164) | 80% | 85% |
| The two interviewers, mostly quieter in the recordings (234) | 56% | 52% |
| Only a plain yes or no, both groups (40) | 65% | 62% |
| No text at all, of 398 | 89 | 105 |
| Wrong text marked certain, of 398 | 13 (84 with no protection) | 23 (42) |

- This split was made after the run, to understand it. It does not change the result: even the close speakers are under 90%.
- With the close speakers only 7 and 5 of 164 answers were silent. Most of their losses are answers the listener heard and wrote wrongly, so a
  different cut cannot bring them back.
- For the interviewers most losses are silence: 82 alone and 100 in place. With no protection it is 61 and 94, so most are already missed by the
  voice check.
- **The tuning audio had no short answers from an interviewer at all**, so the tuning could not show this.
- A 1-word answer is the hardest thing for this listener. Ordinary lines stay at 90 to 92 of 100, as above.

### What was built, and how it behaves

- Cut: voice at 0.5, silence at 0.35 for 0.3 s, 0.2 s added on both sides, pieces of up to 30 s. A piece is kept only if its voice score reaches
  0.94 and at least 4 frames of 32 ms pass 0.5.
- Pieces under 3 s are heard twice, freely and as Arabic. A common English answer from the free reading wins, otherwise the Arabic one. If the two
  differ, the piece is marked uncertain. Words in other alphabets are dropped.
- In 3 of the 2,470 pieces of the long recordings the listener got stuck and repeated itself, about 250 words each. The engine marks them uncertain
  and incomplete, but still returns the repeated text.
- One hour took 57 s, with other work running. Peak memory was 0.29 GB in the helper plus the 2.35 GB model, which is mapped from disk, and about
  0.24 GB in the process that used it. The helper ended by itself when that process was killed.

### Limits

- One marker. The sheet was shuffled and carried no setting name, but text in other alphabets hints at the cut with no protection.
- ArzEn again, so the same rooms and the same kind of interview as the tuning audio. No calls, echo or people talking over each other.
- The four clips were judged by their published labels. Nobody listened to them for a stray voice.
- The marking was lenient in places ("اه" heard as "تمام", or "Yes" kept with the word after it wrong) and the rule still failed.
- Partly kept answers, such as "okay, thanks" heard as "thanks", count as kept.
- In the recordings, the answer's place was found by aligning the whole piece with the published text, because the engine gives no word times.

ESC-50: Piczak 2015, CC BY-NC. MUSAN: Snyder, Chen and Povey 2015, music without vocals from an open copy. Used for measuring only; nothing ships.

## Cohere 2B for dictation (#14)

**Offered as a third choice. TinyASR stays the default, and nothing switches by itself.** TinyASR was not clearly better at any length, so no
switch by length is proposed.

### Short answers, as they would be typed

398 ArzEn clips of 1 or 2 words (dev and train splits), one marker, shuffled, without the listener's name. Right means the same answer is there.

| Right, of 398 | TinyASR | Cohere 2B | No text from either |
| --- | --- | --- | --- |
| Language set to "Detect each time" | 44% (175) | **54% (216)** | 125 |
| Language set to Arabic | 71% (284) | 71% (281) | 53 |

| Right, by length, TinyASR / Cohere 2B | Under 0.8 s | 0.8 to 1.2 s | 1.2 to 2 s | Over 2 s |
| --- | --- | --- | --- | --- |
| Detect each time | 31 / 35% | 41 / 53% | 53 / 63% | 54 / 74% |
| Arabic | 57 / 52% | 73 / 68% | 77 / 80% | 82 / 89% |

**Detection is the larger loss.** In "Detect each time" TinyASR finds no language in 31% of these answers, so nothing is typed with any listener.

### Longer speech, "Detect each time"

| TinyASR / Cohere 2B | Clips | Word errors | English words in English letters |
| --- | --- | --- | --- |
| Arabic phrases of 3 to 6 words | 150 | 51 / **37%** | 21 / **65%** |
| Longer lines mixing Arabic and English | 150 | 37 / **22%** | 6 / **83%** |
| Short English phrases (LibriSpeech) | 80 | 13 / **6%** | |
| One English word, yes or no (Speech Commands) | 80 | 22 / 25% wrong | |

The letters are counted before the word list, which corrects the English words it knows for TinyASR.

### Seconds from release to text

Through the dictation session in an optimised build, with a clip in place of the microphone and no real app to type into. Six turns each. The model
loads while the person speaks, and the file was already in the disk cache.

| | TinyASR, first / next | Cohere 2B, first / next |
| --- | --- | --- |
| Clip of 5.0 s | 0.12 / 0.08 | 0.24 / 0.21 |
| Clip of 19.5 s | 0.31 / 0.28 | 0.77 / 0.74 |

### How it behaves

- TinyASR hears first. If it finds no speech, Cohere is not asked. Otherwise its text is the backup.
- In "Detect each time", Cohere is told the speech is Arabic when TinyASR's text is Arabic. This was chosen on the ArzEn test split, and keeps
  English letters as well as free detection: 407 against 409 of 496 words.
- An answer that is incomplete, repeats a phrase 8 times or more, or stays in another alphabet after a second hearing is never typed. TinyASR's
  text is. None of the 858 clips above needed it, so only made-up answers in the tests exercise it.

### Limits

- ArzEn is interviews, not dictation at a desk. Nobody dictated with a microphone.
- One fast Mac. No slow disk, and no Mac with 16 GB.
- Setting the language to Arabic would fix many short answers, but it leaves 39 of the 80 short English phrases empty.
- Noise and silence were not tried with a different detection rule.

LibriSpeech: Panayotov et al. 2015, CC BY 4.0. Speech Commands: Warden 2018, CC BY 4.0. Used for measuring only; nothing ships.

To repeat: the `CompareListeners` test with `EHKI_COHERE`, and either `EHKI_COMPARE` (a file listing clips) with `EHKI_WRITE_TO`, or `EHKI_TIME`
(clips separated by colons).

## TinyASR update (#3)

**Better, mainly because less speech goes missing. The new version is kept:** `82df8aaa266baacd80f54f80459028dd24e55b31`, from `ded454fb`. The
model files are identical.

| 1,470 ArzEn test clips, 25,373 words | Old | New |
| --- | --- | --- |
| Words dropped | 3,690 | 3,371 |
| Word errors | 38.18% | 37.97% |
| Words swapped / added | 5,432 / 566 | 5,671 / 592 |
| Clips of 2 words or more that came back empty | 76 | 30 |
| Texts that changed | | 168 better, 141 worse |

On the joined hour, utterances mostly lost went from 4 (74 words) to 1 (8 words), in the same 36 s. On the seven reference recordings, six are
identical. One word in the seventh is spelled with one more letter, and the built-in word list already turns both spellings into the same English
word. First words show no gain.

### Security report 176 against how Ehki calls the library

None of it is fixed in `82df8aaa`.

| Item | Reaches Ehki? |
| --- | --- |
| 1. Overflow in `tinylid_log_mel` | No. Never called |
| 2. An internal error stops the whole app | **Yes, and it remains.** TinyASR runs inside Ehki. No input tried here caused one. Full protection needs a separate helper process |
| 3, 4, 5. Crafted model files | No. Model files are checked against fixed checksums at build |
| 6. Context length not capped | No. No context is sent |
| 7. Silence kept in live sessions | No. File mode is used, and an hour of silence showed no growth |
| 8. Push without a limit | No. One second is pushed and drained at a time |
| 9. Lifetime gaps | No. One owner, freed in order, set up before use |
| Medium: broken sample values | Reaches Ehki, harmless. NaN, infinity and huge values never stopped it; only the damaged stretch is lost. A test covers it |

## Repeat it

In `tools/listener-check/`: `marks.json` holds the chosen clips and every mark, without texts or audio, and `score.py marks.json` gives the table under
Meaning. `pieces.py` runs the voice check and cuts (`WIDEN=0` gives the first run). `tinyasr.c` and `listen.py` run the listeners. `sheet.py` and
`page.py` made the blind sheet and the 20-line page from a working folder that is not kept here, since the audio is not ours to ship.

For the cut (#6), `cut/` holds the scripts, and `cut/marks.json` every mark by utterance id, without texts. `confirm.py` and `tracks.py` build the
sets, `probs.py` and `baseline.py` run the cut with no protection, `sheet.py` makes the blind sheet and `total.py` gives the tables. The run itself
goes through the `ListenToFiles` test, with `EHKI_LISTEN_TO`, `EHKI_WRITE_TO` and `EHKI_COHERE` set.
