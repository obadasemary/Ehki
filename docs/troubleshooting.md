# Fix a problem

| What you see | Try this |
| --- | --- |
| Nothing happens when I press the key | Check that Ehki is in the menu bar. Then System Settings → Privacy & Security → Accessibility: turn Ehki off and on |
| It stopped working after I built it again | Without a Developer ID certificate, macOS treats each build as a new app. Remove Ehki from Accessibility and Microphone, then allow it again |
| "Another app is blocking keyboard shortcuts" | An app has locked the keyboard, often for a password. Close that field, or start and stop from the menu bar |
| "No speech heard" | Press **Test** beside the microphone on Home. If it was a very short Arabic answer, set **Language you speak** to Arabic |
| "Not written. Your text is ready" | The field changed while you spoke, or does not accept text. Press **Copy** and paste it |
| English comes out in Arabic letters, or disappears | Choose **Cohere 2B** in Settings → Listeners, or add the word on the Words page |
| One word is always wrong | Press **Fix a word**, and leave **Remember it next time** on |
| "Written as spoken: …" | The translation did not work, so your own words were written. The pill names the reason. Choose a smaller model in Settings → Translate if it is often too slow |
| "Written as spoken: connect ChatGPT again" | The sign-in ended. Settings → Translate → **Continue with ChatGPT** |
| "Gemma 4 was too slow" | It needs about 8 GB of free memory. Close big apps, or choose another translator |
| "Written as spoken: a number was missing" | A number was missing from Gemma 4's English, so your own words were written. Say it again, or write that one yourself |
| "Gemma 4 is not on this Mac" | Its file is missing. Settings → Translate → **Download** |
| Claude Code or Antigravity does not connect | Open `claude` or `agy` in Terminal and check that it is signed in, then press **Connect…** again |
| ChatGPT does not connect | It needs a ChatGPT Plus or Pro plan, and you have to allow Ehki to use it on OpenAI's page |
| The first dictation after a break is slow | The model is loading. Turn on **Keep Cohere 2B ready** or **Keep QwenCleo ready** |

## Read the log

The log holds the key actions, how text was written, and the name of the app it went to. It never holds what you said.

```
/usr/bin/log show --last 15m --info --style compact --predicate 'subsystem == "app.ehki"'
```

| Line | Meaning |
| --- | --- |
| `key action=begin` | Started listening |
| `key action=lock` | Two presses: it keeps listening without holding |
| `key action=tap` | One quick press, so nothing is written |
| `key action=finish` / `cancel` | Stopped and writing / thrown away |
| `first sound after …` | How long the microphone took to start |
| `route=… result=…` | How the text was written, and whether it worked |
| `refused reason=…` | Why it was not written |

Still stuck? [Open an issue](https://github.com/obadasemary/Ehki/issues/new) with those lines, your macOS version and the app you were writing in. Read them first: they name the apps you used.
