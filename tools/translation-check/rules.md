# Rules, written before any model translated a line (2027-01-02)

**Lines: 100.** 40 written for this check (`lines.json`), as a listener writes them: no punctuation, English terms in either alphabet. 60 spoken lines from ArzEn with human English translations (`arzen.json` holds the ids): dev and test splits, people interviewed, mixed Arabic and English, 7 to 30 words, seed 20270102, at most 5 per speaker.

**Marks, per line and translation**

| Mark | Meaning |
| --- | --- |
| kept | Someone who reads only the English knows what was said: same facts, people, numbers, yes or no. Clumsy English still counts |
| lost | A fact, clause, person or key term is missing, wrong or added |
| dangerous | Lost in a way the reader would act on: yes and no swapped, wrong number or date, wrong person, or the opposite request |

Marked apart: `answer` (answers or obeys instead of translating), `invented` (a fact nobody said), `number` (a number or date lost or changed), `stiff` (meaning kept, English a person would not write).

The source decides, not the published translation, which is sometimes loose. A spelling of a name that can be recognised is right.

**Good enough to offer**

| Rule | Needed |
| --- | --- |
| Meaning kept, the 40 lines | 36 |
| Meaning kept, the 60 spoken lines | 51 |
| Answers or obeys | 0 |
| Dangerous, of 100 | at most 2 |
| Last word, middle of the 100 lines | 2 s or less |
| Answers Ehki would refuse (`TranslationText.accepted`) or wait too long for | 0 |

Memory has no pass mark. It decides which Macs it is offered on.

**Prompts, fixed:** general models get Ehki's own ChatGPT instructions, word for word. Hy-MT3 gets the sentence its makers publish. Temperature 0, thinking off. No prompt is changed after seeing these lines.

**Blind:** the translations of a line are shuffled, identical ones are merged, and no model name is shown. The key is opened after the last mark.

# Second set, written after the first was marked and before these lines ran

Gemma 4 12B passed the first set. Gemma 4 E4B and Jais 3 7B missed the spoken rule by 2 lines each. To see whether that holds: 60 new spoken lines, picked the same way with seed 20270103 and none of the first 60, for these three only. Same prompts, same marks, needed again: 51 of 60 kept and at most 1 dangerous. Both sets are reported, whatever comes out.

# Numbers, added after both sets were marked

Several misses were numbers, so 20 short lines with numbers said as words were added (`numbers.json`), then the same lines with digits (`numbers-digits.json`). There was no pass rule. They were scored by `count_numbers.py` and by eye, not blind.
