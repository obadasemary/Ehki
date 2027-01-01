# Ehki voice (phase 1) plan

**Goal:** hold Right Option, speak, release, and the text lands at the cursor, with TinyASR or QwenCleo listening.
**Spec:** `docs/superpowers/specs/2027-01-01-kalam-voice-design.md`
**Execution:** native, in one session. No commits until Obada asks; the folder is not a git repo yet.

**Constraints:** Swift 6, macOS 15+, Apple silicon. No audio written to disk, no dictated text in logs. Network only for the QwenCleo
download. Sign with team KM569NM77P only. Interface in English and Arabic.

**Layout:** `CTinyASR` (C headers), `EhkiCore` (pure logic), `EhkiEngines` (models), `Ehki` (app). Tests for the middle two.

- [x] 1. `TinyASREngine.transcribe([Float], language:) -> String`. Test: recordings 01 to 07 give the same text as the Python helper.
- [x] 2. `WordList.apply`, `Cleanup.clean`. Tests: saved transcripts of 01 to 07 from both listeners; prefixes و ف ب ل ال لل; ordinary
      Arabic words untouched.
- [x] 3. `HoldKey` state machine. Tests: hold, short press, double-tap, other key, Esc, limit.
- [x] 4. `DictationSession` with fakes. Tests: fallback to TinyASR, no speech, cancel while working, one dictation at a time.
- [x] 5. App: key tap, recorder, pill, inserter, menu bar. First runnable build.
- [x] 6. `LlamaServer`, `QwenCleoEngine`, `ModelStore`. Tests: recordings through the real engine; resume, bad checksum, not enough space.
- [x] 7. Setup and Settings windows, Arabic interface, icon.
- [ ] 8. Signed app, README, a fresh review of the code.

**Review focus:** the app in front changes while working; password fields; silence; a very long dictation; Ehki crashing while the
QwenCleo helper runs.

**State, 2027-01-01:** built, signed and installed at `~/Applications/Ehki.app`. Not yet tried with a real microphone, the key, or text
insertion, because those need Obada to grant the two permissions. Later work follows the Ehki build plan (`2027-01-01-ehki-build.md`).
