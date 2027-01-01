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

- **Sound stays on the Mac.** It is never written to a file or sent.
- **No dictated text in the log.**
- **Nobody's words are changed in meaning.** Cleanup is fixed rules only.
- Every text on screen exists in both English and Arabic, and both layouts are checked.
- New behaviour comes with a test. Code has no explanatory comments; names should do that job.
- Claims about accuracy come with a measurement on public audio.

**Never attach a recording of a real person to an issue** unless they agreed. Describe it, or make one up.

## Words

The easiest way to help: add words that get written wrong to `Sources/EhkiCore/BuiltInWords.swift`, with the Arabic spellings you saw. Leave out anything that is also an ordinary Arabic word.
