# Contribute to Ehki

Issues are welcome in Arabic or English. For anything larger than a small fix, open an issue before writing code, so nobody works for nothing.

## Build and test

```
make engines
make app
make test
```

Tests that need a downloaded model or a private recording skip themselves.

## What matters here

- **Sound stays on the Mac.** It is never sent, and it is written to a file only for a meeting that the person started.
- **No dictated text in the log.**
- **Nobody's words are changed in meaning.** Cleanup is fixed rules only. Translation is the one exception, and only for people who turned it on.
- **Tests never call OpenAI.** They use the fake server in `Tests/EhkiTranslationTests`.
- Every text on screen exists in all nine languages, and a test checks that none is missing. Arabic and English layouts are both looked at.
- New behaviour comes with a test. Code has no explanatory comments; names should do that job.
- Claims about accuracy come with a measurement on public audio.

**Never attach a recording of a real person to an issue** unless they agreed. Describe it, or make one up.

## Translations

French, German, Japanese, Portuguese (Brazil), Simplified Chinese, Spanish and Turkish were not checked by native speakers yet. Corrections are very welcome: each language is one file in `Resources/<language>.lproj/Localizable.strings`. To add a language, copy a folder, then add it to `InterfaceLanguage` and `CFBundleLocalizations`.

## Words

The easiest way to help: add words that get written wrong to `Sources/EhkiCore/BuiltInWords.swift`, with the Arabic spellings you saw. Leave out anything that is also an ordinary Arabic word.
