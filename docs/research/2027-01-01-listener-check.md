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
