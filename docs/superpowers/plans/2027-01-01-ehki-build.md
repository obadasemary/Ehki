# Ehki build plan

Approved by Obada on 2027-01-01. One coordinator thread, several execution threads at the same time.

**Designs:** `docs/superpowers/specs/2027-01-01-kalam-voice-design.md` (phase 1) and
`docs/superpowers/specs/2027-01-01-kalam-interface-and-meetings-design.md` (window and meetings). The mockup is in `docs/mockups/`.

## Who owns what

| Thread | Issues | Owns these files |
| --- | --- | --- |
| Insertion | #13 | `Sources/Ehki/TextInserter.swift`, new `Sources/EhkiCore/Insertion*.swift` and its tests |
| Listeners | #3, #6 | `scripts/engines.sh`, `Vendor/tinyasr`, `Sources/CTinyASR/`, `Sources/EhkiEngines/` and its tests, new `tools/listener-check/`, `docs/research/2027-01-01-listener-check.md` |
| History storage | #7 | `Sources/EhkiLibrary/`, `Tests/EhkiLibraryTests/` |
| Window | #7 | Everything else in `Sources/Ehki/`, `Sources/EhkiCore/` except the insertion files, their tests, `Resources/` |
| Capture tool | #5 | new `tools/capture-check/` |
| Coordinator | all | `Package.swift`, `Makefile`, other `scripts/`, `README.md`, `CLAUDE.md`, `docs/` otherwise, the installed app, Roadmap #12, closing issues |

Need a change in a file you do not own? Describe it in your final reply, or write to the coordinator thread if it blocks you.

## How to work without stepping on each other

The coordinator commits and pushes to the private repository. Other threads do not commit. Each thread works in a private copy:

```
W=.work/<thread>; mkdir -p $W
rsync -a --exclude .build --exclude .work --exclude build --exclude Vendor --exclude recordings ./ $W/
ln -s ../../Vendor $W/Vendor; ln -s ../../recordings $W/recordings
```

Build and test inside the copy. When it is green, copy only the files you own back to the main folder, then build and test the main folder
once. If the main folder is broken by someone else, say so and do not fix their files. The Listeners thread copies `Vendor/tinyasr`
instead of linking to it, and replaces the real one only after the tests pass.

## Agreed interfaces

- `Sources/EhkiLibrary/DictationLibrary.swift` is the contract between the history storage and the window. It may gain things; nothing in it
  is renamed or removed without the coordinator.
- History storage provides `public actor EncryptedLibrary: DictationLibrary` with `init(folder: URL, key: SymmetricKey) throws`, and
  `public enum LibraryKey { static func load() throws -> SymmetricKey }` (Keychain).
- `Inserting` also reports `lastPlace` (app, and whether it is private), which History uses. `InsertionResult.unconfirmed` means the text may have landed, so it is never written again.

## Order

1. Now, side by side: the five threads above.
2. Then: a fresh review of all the code (#2), the window wired to the real storage, install.
3. Obada, at the Mac: permissions and the first live try (#1, #13), then the capture check with one real call (#5).
4. Meetings (#8) start only if both checks pass. AI accounts (#9) after that.
