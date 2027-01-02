# Nabra: build notes for SwiftUI

Design only. Pictures are beside this file, icon files in `icon/`, movement in `motion.html`, sources in `source/`.

## What the two colours mean
One voice (the bars) in the middle, two languages around it: `arabic` on the right, `english` on the left, `blend` where they mix, as in one Egyptian sentence. Use these three colours **only for language**: the mark, the five bars beside each dictation (violet for its share of Arabic letters, blue for English), and "Letters written". The five bars always have the same shape, because sound is never kept. Always keep words or numbers next to them, so colour is never the only sign. Buttons, selection and charts use `accent`.

## Themes: one table, so a new theme is only a new column
Put it in one JSON file (`source/themes.json` has this shape) and read it into a `Theme` value in the environment. Store two settings: theme name, and light, dark or same as the Mac (`preferredColorScheme(nil)`). Default: Nabra, same as the Mac.

| Name | Nabra light | Nabra dark | Sand light | Sand dark | Solarized light | Solarized dark | Hibiscus light | Hibiscus dark | Ink light | Ink dark |
|---|---|---|---|---|---|---|---|---|---|---|
| `page` | `F6F8FC` | `0F1526` | `FAF3E7` | `211812` | `FDF6E3` | `002B36` | `FDF3F4` | `230B16` | `FAFAFA` | `151516` |
| `rail` | `EAEEF7` | `0B101E` | `F1E5D1` | `19120D` | `F6EEDA` | `00232D` | `F8E4E8` | `1A0710` | `EFEFF0` | `0E0E0F` |
| `card` | `FFFFFF` | `18203A` | `FFFCF6` | `2E221A` | `FDF6E3` | `002B36` | `FFFFFF` | `341322` | `FFFFFF` | `202022` |
| `line` | `DAE0EC` | `2B3557` | `E5D5BA` | `4B392C` | `D8D1BC` | `1F4C58` | `EED2D9` | `552438` | `DCDCDE` | `3A3A3D` |
| `ink` | `171B2E` | `EEF2FF` | `33231A` | `FBEFDD` | `073642` | `EEE8D5` | `35101F` | `FFEEF1` | `141415` | `F5F5F6` |
| `dim` | `566079` | `A4B0CF` | `70594A` | `CBB299` | `586E75` | `93A1A1` | `7B5060` | `D9AAB8` | `5B5B61` | `ABABB2` |
| `accent` | `4560E0` | `6E8DFF` | `B8572B` | `E58A55` | `268BD2` | `268BD2` | `C22458` | `F0588A` | `2B2B2E` | `8A8A94` |
| `link` | `3A52CC` | `A3B9FF` | `98431C` | `F5B084` | `1B6DA8` | `5DB0EA` | `A81B4A` | `FF9DBB` | `141415` | `F5F5F6` |
| `wash` | `E3E9FD` | `243056` | `F7E1CB` | `47301F` | `EEE8D5` | `073642` | `FBDFE6` | `561B34` | `E7E7E9` | `343437` |
| `voice` | `232654` | `F0FBFF` | `4A2C1C` | `FFF4E2` | `073642` | `FDF6E3` | `4B1029` | `FFF3EE` | `141415` | `FFFFFF` |
| `english` | `008FC4` | `3FE3FF` | `2F7396` | `7CC4E6` | `268BD2` | `268BD2` | `D9691A` | `FFA85C` | `1F5FD6` | `6FA3FF` |
| `blend` | `4B6BE8` | `86AEFF` | `9A6A62` | `D2A79A` | `6C71C4` | `6C71C4` | `D04A3C` | `FF7F74` | `85528C` | `B48AAE` |
| `arabic` | `8B35DE` | `B77BFF` | `C2542B` | `F58A55` | `D33682` | `D33682` | `B81D5E` | `FF5F97` | `E03A24` | `FF6E57` |
| `glow` | `B9CBFF` | `3F63D8` | `F5C998` | `A85A2C` | `EEE8D5` | `0E5468` | `FFC0CC` | `A32456` | `E0E0E4` | `48484E` |
| `danger` | `C42B3A` | `FF8A8A` | `B3261E` | `FF9A8C` | `C02A27` | `FF8580` | `A8201A` | `FF9C90` | `B92318` | `FF9085` |
| `warning` | `7A4300` | `F4C482` | `744600` | `F5CB7A` | `7F5F00` | `E0B030` | `7A4300` | `F8C67E` | `714400` | `F2C572` |
| `warningWash` | `FBEBD3` | `3A2D1B` | `F8E3B8` | `43321A` | `EEE8D5` | `073642` | `FCE6CC` | `472A18` | `F6EAD2` | `382E1D` |
| `good` | `1B6E48` | `7FD6A8` | `3E6B35` | `A9CF92` | `5E6C00` | `A9BC1F` | `2D6B4A` | `97D3AD` | `22693F` | `8CCBA0` |

- **Use:** `page` window, `rail` sidebar, `card` boxes and pill, `line` borders, `ink` text and main button (its text is `page`), `dim` second text, `accent` switches, charts and selection ring, `link` links and selected sidebar text, `wash` selected background, `voice` bars, `glow` only behind the big mark, `good` / `warning` / `danger` messages.
- **Solarized:** `page`, `card`, `wash`, `ink`, `dim`, `accent`, `english` (blue), `arabic` (magenta), `blend` (violet) and `voice` are original Solarized values. The original has too little contrast or no value for the rest, so `rail`, `line`, `link`, `glow`, `danger`, `warning` and `good` are derived. `dim` in light uses base01 instead of base00 for the same reason.
- **Checked:** `python3 source/check.py` tests 250 pairs: text at least 4.5:1, shapes at least 3:1. All pass. Borders (`line`) are decoration and are not counted. Run it after adding a theme.
- Turn off `glow` and use `ink` for borders when Increase Contrast is on.

## Sizes (points)
| What | Value |
|---|---|
| Home title / first-run title | 34 bold / 27 bold |
| Page title | 22 bold |
| Dictation text / body | 14.5 / 14 |
| Section title / controls | 13 semibold / 13 |
| Small text | 12 |
| Big number / small numbers | 32 / 21 bold, `monospacedDigit()` |
| Sidebar / window | 180 wide / 800 wide to start |
| Page padding / between cards / before a section | 24 / 10 / 20 |
| Row | 46 at least, 14 from the sides, 12 between parts |
| Corners: card, sidebar row, button, small button | 12, 8, 8, 7 (`.continuous`) |
| Button height: normal, small | 32, 26 |
| Pill | 50 high, full round, mark 36 |
| Big mark: Home, first run | 168, 150 |
| Edge mark: ready, in use, pointed at | 6 × 46, 18 × 64, 32 × 64 |

**Font:** the system font everywhere (SF Pro with SF Arabic). It covers all the app's languages, matches the native controls and needs nothing shipped. Apple does not allow bundling SF, and there is no need to.

## The mark
| Where | Drawing |
|---|---|
| 128 and up | 29 lines, 5 bars: `ehki-1024.svg` |
| 64 | 11 lines over a soft fill, 3 bars: `ehki-64.svg` |
| 32, 16, sidebar, pill | Solid form with the same outline and tilted opening: `ehki-32.svg`, `ehki-16.svg` |
| Menu bar, 18 pt | One colour, template image: `menubar-*.svg`. Waiting has three dots, recording is filled with tall bars cut out, thinking is cut in two and turns |

In the iconset use the 32 drawing for `16@2x` and `32`, and the 64 drawing for `32@2x`. In the app draw the mark with `Canvas` from the formula in `source/mark.js`; the menu bar files use a mask, so draw those in code too. Never mirror the mark in left-to-right languages.

**Dock icon: follows the theme** (changed in #39). While Ehki runs it sets `NSApp.applicationIconImage`; while it is closed, a small Dock tile plug-in shows the icon of the chosen theme. Nothing is ever written into the app: `NSWorkspace.setIcon` can break its signature and updates, so Finder keeps the Nabra icon.

**Edge mark:** always the dark colours of the current theme, with a thin light border, so it shows over anything. Arabic colour on top.

## Movement
| State | Normal | Reduce Motion |
|---|---|---|
| Waiting | Still. No timer runs | Same |
| Recording | Bars follow the voice: up in 60 ms, down in 180 ms. Opening widens (the 10 and 12 in the formula shrink by up to 30%), whole mark grows up to 5% | Bars only, 4 steps a second |
| Thinking, translating | One turn every 6 s, constant speed. Dots stay upright | No turn. Fades 100% to 60% and back every 1.6 s |
| Done | Returns to place in under 0.5 s, then ✓ | ✓ at once |
| Problem | Mark turns grey, `!` appears. No shake | Same |

Use `TimelineView(.animation(paused:))`, paused when waiting. The menu bar mark needs only about 10 frames a second.

## Native controls
Window and its three buttons, `Toggle(.switch)` with `accent` tint, `Picker` (menu and segmented), `Menu`, text fields, search field, alerts, tooltips, keyboard focus ring, scroll bars, SF Symbols for all small icons. **Drawn by us:** the mark, five bars, pill, edge mark, cards, sidebar row background, theme previews, and the charts' colours (Swift Charts).

Everything follows the language direction by itself; only the mark does not flip. Home's four facts sit in a 2 × 2 grid so long German words fit.

## New texts to translate
Ready (جاهز) · Look (الشكل) · Theme (الألوان) · Light or dark (فاتح ولا غامق) · Match the Mac (زي الماك) · Light (فاتح) · Dark (غامق) · The Dock icon follows the theme, not this choice. (أيقونة احكي في الـ Dock بتتغير مع الألوان، مش مع الاختيار ده.) · Nabra (نبرة) · Sand (رمل) · Hibiscus (كركديه) · Ink (حبر). "Solarized" stays as it is. All other texts in the pictures are the app's own.

## Not drawn
"Which edge" and the "Keep … ready" switches keep their place and use the normal settings row.

"Microphone did not start" and "Not translated or written" use the same grey mark with "!" as the other problems.
