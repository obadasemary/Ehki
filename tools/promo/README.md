# The promo videos

Every frame is drawn by the app's own code for the jellyfish, its movements and its woven words (`Sources/Ehki/Qandeel.swift`, `QandeelMovements.swift`, `MarkShape.swift`, `IntroWords.swift`), in the light Sand colours. No window opens and no microphone is used. All the text is sample text.

```
tools/promo/build.sh                     # the renderer, in .work/promo/render
tools/promo/still.sh typing tall 1 5 9   # pictures at these seconds
tools/promo/film.sh typing tall          # 1080x1920, for Shorts and Reels
tools/promo/film.sh typing wide          # 1920x1080, for X
```

`MUSIC=first` or `MUSIC=oud` before `film.sh` picks another sound; the default is `kanun`. `tools/promo/sound.sh typing tall oud` puts another sound on a finished film without drawing it again.

Needs macOS and `ffmpeg`, and the recordings below in `.work/promo/recordings/` as `kanun.mp3`, `darbuka.mp3`, `oud.mp3` and `picnic.mp3`. Finished videos land in `.work/promo/`, which git ignores.

| Part | Source | Licence |
| --- | --- | --- |
| Pictures and movement | This repository | MIT |
| Tune and arrangement | Written for this film, in `Recorded.swift` | MIT |
| Qanun notes | [kanun_moderate_Chromatic_moreIsolated](https://freesound.org/s/211133/) by barisbozkurt | CC0 1.0 |
| Darbuka, also used for the key taps | [Darbuka Drum Percussion](https://freesound.org/s/538253/) by McDrok_the_RhythmDoc | CC0 1.0 |
| Font | [IBM Plex Sans Arabic](https://github.com/google/fonts/tree/main/ofl/ibmplexsansarabic), Bold and SemiBold, in `fonts/` | SIL Open Font License 1.1, in `fonts/OFL.txt` |

Other sounds that were made and not used: `first`, made from numbers in `Sound.swift`; `oud`, with [oud.wav](https://freesound.org/s/115399/) played by Hamza Zeytinoglu and recorded by xserra (CC BY 4.0, so a post with it must name them); and `picnic`, with [Go to the Picnic](https://freemusicarchive.org/music/Loyalty_Freak_Music/POSITIVE_ATTITUDE_/Loyalty_Freak_Music_-_POSITIVE_ATTITUDE__-_01_Go_to_the_Picnic/) by Loyalty Freak Music (CC0 1.0).

The [post texts](posts.md) go with the first video.
