# How the Numbers page counts

Everything is counted on the Mac, from the history you keep. Ehki stores no total, streak or score anywhere, so a number can only come from dictations you can still see in History. Nothing is sent.

With **Words, settings and numbers** turned on under [iCloud](icloud.md), the totals of each day are also kept in your own iCloud. They stay when older history runs out, and include your other devices. Apps and hours still come only from the history on this Mac.

## What is saved

Each encrypted record can hold two more values: how long the recording was, and how long you waited for the text. Both are optional.

- Records from before this existed still open. They count for words, apps, times and the streak, but not for time saved or speaking speed.
- An Ehki from before this existed opens new records with nothing missing. If you fix a word there, it writes the record again without the two times, and that dictation stops counting for time saved.

Waiting starts when you finish speaking and ends when the text is written. After Undo or Retry both waits are added, without the pause between them. When Ehki writes in English, waiting includes the translation.

For a translated dictation, time saved and speaking speed count the words you said, not the English ones. Every other number counts the text that was written.

## The numbers

| Number | How |
| --- | --- |
| Periods | Today, 7, 30, 90 and 180 days, and a year (365 days), are whole calendar days that include today. All time starts at the oldest dictation you keep |
| Words | Counted in the text that was written |
| Time saved | Time to type the words you said at your typing speed, minus speaking and waiting, never below zero. Slow dictations are subtracted too. Only dictations with both times count, and the page says how many and since when |
| Typing speed | 40 words a minute until you change it |
| Speaking speed | Words you said divided by speaking time, for the same dictations. Shown after half a minute of speech |
| Chart | By hour for today and by day for 7 and 30 days, by week for 90 and 180, and by month for a year. All time uses days, weeks, months or years, depending on how far it goes back. Shown after 10 dictations |
| Letters | Arabic and English letters in the written text. Digits and marks are left out |

Home says "this week", which is the calendar week. The page says "last 7 days", so the two can differ.

## The streak

A day counts when you keep at least one dictation from it. Days follow the calendar and time zone the Mac uses now, including days with a clock change. After travelling, the same moments are read in the new zone.

| When | What happens |
| --- | --- |
| Nothing said yet today | The streak still stands, marked "up to yesterday". It ends when today ends |
| History is off | No current streak is shown, because Ehki cannot know it. The best one in what you kept stays, and the page says new dictations are not counted |
| History is turned on again | Days without kept dictations are gaps |
| History is kept for 30, 90, 180 or 365 days | Only those days are looked at, and longer periods are hidden. A streak that fills them says, for example, "30 days or more" |
| A dictation is deleted | It leaves every number. If it was the only one that day, the streak breaks there |
| All history is deleted | The page is empty and the streak starts again |
