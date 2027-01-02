# iCloud

Only the official release can use iCloud, because Apple ties it to one signed app. A copy you build yourself shows no iCloud and works as before.

All three switches start off. Nothing is read or written in iCloud until you turn one on.

| Switch | What goes to your iCloud |
| --- | --- |
| Words, settings and numbers | Your words; the language you speak, ready lists, typing speed and look; totals of each day |
| Dictation history | The text of each dictation and the details kept with it, sealed with a key from your iCloud Keychain |
| Meetings | The name, dates, written text with speakers and times, and notes of each finished meeting, sealed with the same key |

Never sent: sound of any kind, speech models, speaking keys, the microphone, the Dock choice, which listener is chosen, and the accounts for writing in English.

Everything goes to your own private iCloud database, in encrypted fields. History and meetings are also sealed before they leave the Mac, so they need iCloud Keychain.

A meeting goes to iCloud only when its transcript is ready. While it is being recorded, written or written again, the last finished copy stays as it is. A meeting that comes back opens with its text and notes, and says that its sound is not on this Mac.

## What can delete what

- Something missing never deletes anything. A Mac with no data fetches from iCloud, and a copy missing from iCloud deletes nothing on the Mac. Only what you delete yourself is deleted elsewhere, through a mark that says so.
- Nothing is sent before everything in iCloud was fetched once.
- If the whole copy disappears from iCloud, Ehki asks whether to send it again.
- If this Mac changes to another iCloud account, all switches turn off and nothing goes to the new one.
- **Delete all history** asks whether to delete here only, or everywhere.
- iCloud keeps history for as long as the shortest limit among your Macs. The others keep their own copies. Meetings have no limit: they stay until you delete them.
- Deleting the history never deletes a meeting. Deleting a meeting deletes it everywhere, and deleting only its sound changes nothing in iCloud.

When two devices change the same thing, the later change wins. For a word, everything it was heard as is kept from both. For a meeting, the whole later version wins, except that a deletion always wins.

## The code

`Sources/EhkiSync` holds all of it and does not depend on the app. `Sync` decides, behind the small `Cloud` protocol. `CloudKitCloud` is the real one, on `CKSyncEngine`, and `FakeCloud` is what the tests use. An item over 200 KB, such as a long meeting, travels as a file attached to its record, because one record holds at most 1 MB.
