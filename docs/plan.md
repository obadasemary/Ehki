# Ehki: findings and proposed plan

Date: 2027-01-01. Status: background notes. The design to approve is `docs/superpowers/specs/2027-01-01-kalam-voice-design.md`; where
they differ, the design wins.

## Where it started

An earlier session tried LocalScribe from
https://x.com/codezilla_/status/2138246914860609861. Obada likes the idea but not the app, which feels messy, and wants an optional
GPT translation that uses the person's own ChatGPT subscription, so Arabic prompts reach AI tools in English.

## What we learned from LocalScribe

- TinyASR on the M4 Pro: about 0.2-0.6 s for a short synthetic clip. Not yet measured on real Egyptian speech.
- Jais 3 7B: under 1 s per sentence when loaded; the first speech-to-English run took about 14 s. 5.6 GB on disk.
- 8 written Egyptian sentences: 6 kept the meaning, 2 had a wrong word (Bitrise became "Petraz", الحوار became "dialogue").
- Electron apps (T3 Code) accept the direct Accessibility insert and show nothing; Cmd+V works there.
- Structure: one 742-line Swift file, a new Python process per dictation, FFmpeg needed, two separate vocabularies
  (one hard-coded in Python), ad-hoc signing, so permissions are lost on every rebuild.
- TinyASR has a C API, static library and headers, and supports live streaming. Swift can call it directly: no Python or FFmpeg.

## ChatGPT subscription

Officially supported by OpenAI, in preview, for open-source and locally hosted apps.
Paid or remotely hosted apps go through an interest form.

Checked again in the official pages on 2027-01-02, and built. Open-source apps need no approval, no registration by the author and no client secret.

- OAuth + PKCE in the system browser, loopback callback on 127.0.0.1, one client ID issued at first sign-in.
- Scopes: openid profile email offline_access resource.invoke chatgpt.tokens.use.direct
- Then POST https://api.openai.com/v1/responses with the access token, `store: false`, `stream: true`.
- `temperature` and `max_output_tokens` are rejected. Audio input and the transcription API are not supported, so speech
  recognition stays on the Mac and only text goes to GPT.
- No Codex SDK or app-server needed: a translation is one HTTP request.
- ChatGPT Plus and Pro qualify. Plus has a five-hour limit shared with every app that uses the plan; each app can also get its own limit in ChatGPT's settings.
- Models come from `GET /v1/models` for that account. Access tokens last an hour, refresh tokens 30 days, and each refresh replaces the token.
- Not verified: real latency and translation quality. Nothing has been signed in or called yet.

Sources:
- https://developers.openai.com/siwc/token-sharing-open-source
- https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations
- https://loginwith.ai/developers/chatgpt (independent guide: endpoints, scopes, no-approval claim)

## Claude

Two ways, both optional. Ehki never shows a Claude sign-in and never reads or stores Claude credentials.

1. Through the person's own Claude Code (uses their subscription). Ehki runs the unmodified `claude -p` already installed and
   signed in on the Mac. This is how T3 Code does it: it starts the user's `claude` binary through the Agent SDK.
   - Measured once on this Mac: one sentence with Haiku, 4.0 s including startup; "Bitrise" came out right (Jais: "Petraz").
   - Flags used: `--model haiku --tools "" --strict-mcp-config --setting-sources "" --no-session-persistence --system-prompt ...`
   - To try: keep one process open with `--input-format stream-json` to avoid the startup cost.
   - Needs Claude Code installed, and its sign-in expires and must be renewed there.
2. API key from Claude Console, stored in Keychain, one HTTP request to the Messages API, pay per use. Clearly allowed.

Policy: Anthropic's legal page says third-party developers may not offer claude.ai login or route requests through plan
credentials on behalf of users, and that it does not stop a person signing in to the unmodified Claude Code binary. T3 Code's FAQ
says its use is within the terms, but that is T3's statement, not Anthropic's. So way 1 is for personal and free open-source use,
off by default; ask Anthropic before any paid release. Never copy the OAuth token out of Claude Code.

Sources:
- https://code.claude.com/docs/en/legal-and-compliance
- https://code.claude.com/docs/en/agent-sdk/overview
- https://github.com/pingdotgg/t3code (docs/user/faq.md, docs/user/providers-claude.md)
- https://github.com/pingdotgg/t3code/issues/51265 (why reading the token directly is a concern)

## The product (corrected by Obada, 2027-01-01)

Same idea as https://estarsel.ai: speak dialect mixed with English, the finished text lands at the cursor. Ours does the voice part
on the Mac, and the person picks who translates, if anyone.

1. Hear (on the Mac): TinyASR turns speech into text. Jais is a text model and cannot take audio.
2. Clean up (on the Mac): remove fillers, fix punctuation, write technical terms in Latin letters. Like Wispr Flow. Jais does this only
   with worked examples and a safety check; it once answered a dictated question instead of cleaning it. QwenCleo-ASR is the alternative.
3. Translate to English (optional, off by default): ChatGPT/Codex, Claude, Gemini, or Jais for fully offline. The person's choice.

Worth taking from Estarsel: hold a key to speak and release to paste, "English" or "As spoken", a vocabulary where each word has a
note saying what it is, and fixing a misheard word from History. Estarsel sends audio and text through its server; ours would not
send audio anywhere.

### How each provider can connect

| Provider | Subscription | Otherwise |
| --- | --- | --- |
| ChatGPT | Official sign-in for open-source and local apps (preview) | API key |
| Claude | Apps may not offer Claude.ai login or route requests through a plan. A person may sign in to the unmodified Claude Code themselves; products that run it need the Commercial Terms. Unclear for a small open-source app that calls it | API key |
| Gemini | A Google forum reply says an app wrapping `agy` with a personal plan is not allowed and can get the account suspended; own scripting is fine | Google AI Studio API key |

Read again on 2027-01-02: Google's [Antigravity terms](https://antigravity.google/terms) now allow running the unmodified `agy` from another app, so the reply
above is older than the terms. Both API keys are for business or professional use, "not for consumer use". All four ways are built, each behind a short warning.
See [how it works](how-it-works.md#the-other-translators).

- https://code.claude.com/docs/en/legal-and-compliance
- https://discuss.ai.google.dev/t/can-a-third-party-desktop-app-run-the-official-antigravity-cli-with-the-user-s-own-google-ai-pro-ultra-subscription/190447

### First measurement (one made-up sentence, one run each)

| Step | Time | Result |
| --- | --- | --- |
| Jais cleanup, already loaded | 1.1 s | Good, but kept one repetition and wrote Bitrise as "Petraize" (it was not told the name) |
| Jais translation | 1.0 s | Correct (told the name Bitrise) |
| Claude Haiku through `claude -p` | 1.6 s | Correct, dropped "again" |
| Codex through `codex exec`, low effort | 6.8 s | Correct; 11k tokens for one sentence, so call the API directly instead |

## Approaches

1. New Swift app on the same engines (recommended). Clean structure and our own design; we rebuild hotkey, recording and insertion.
2. Refactor LocalScribe in a fork. Working app throughout, but nearly every part gets replaced and the design is inherited.
3. Small pull requests to LocalScribe. Least work, and its owner decides the direction.

## Phases

Decided by Obada: Mac only, open source, people use their own subscriptions. Phases are in the design document.
