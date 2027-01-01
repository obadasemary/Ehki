# Ehki (احكي)

A new macOS menu-bar app: speak Egyptian Arabic or English, and the text lands where the cursor is, as spoken or translated to English. Every session about this app runs from this folder.

- Read `docs/superpowers/specs/2027-01-01-kalam-voice-design.md` first, then `docs/plan.md` for background. Design approved 2027-01-01; the window and meetings design is `docs/superpowers/specs/2027-01-01-kalam-interface-and-meetings-design.md`, and the current build plan is `docs/superpowers/plans/2027-01-01-ehki-build.md`.
- Tasks and proposals are tracked in GitHub issues at `obadasemary/Ehki` (private; code is pushed there, `main` is the working branch). Obada asked for an issue for every proposal, so they can follow along there. Search first, then open one: English title, one English line, then short Egyptian Arabic in `<div dir="rtl">`. Labels: `proposal` (waiting for a yes), `task` (agreed work), `needs-obada` (also assign `obadasemary`). Add it to the pinned Roadmap issue and the matching milestone, comment when something changes, and close it once verified. Read the comments on the relevant issue before starting. The repo may become public, so nothing private goes in: no employer, recordings, transcripts, or local paths outside this repo.
- Obada's recordings in `recordings/` are private: never commit or upload them.
- `~/Developer/LocalScribe` is the reference app (MIT, by islamh-mahfouz), with a local uncommitted change that pastes into Electron apps.
- Models already on this Mac: `~/.local/share/localscribe/` (TinyASR, Jais 3 7B GGUF, llama.cpp runtime).
- Build with `make engines` once, then `make app`; test with `make test`. Sign only with team KM569NM77P, chosen by hash: two other certificates in the keychain carry the same name but belong to a company and must never be used.
