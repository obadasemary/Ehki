# Cohere 2B trial results

2 January 2027, on an iPhone 15 Pro Max and an iPad Pro 11 (M4), both on 27.2.1. The same model file and engine as the Mac app: Cohere Transcribe 2, Q8, 2.35 GB, TranscribeCpp 0.6.0. Memory is in MiB, times in seconds.

Each time covers two passes, one with the language left open and one in Arabic, because the Mac app listens twice to pieces of 3 seconds or longer. One pass takes about half. The clips are synthetic Egyptian Arabic mixed with English.

## Answers

| Question | iPhone | iPad |
|---|---|---|
| Cohere 2B in the app | **Go** | **Go** |
| The keyboard hands sound to Cohere in the background | **Survives at a normal pace, on the processor only, but too slow.** 4.8 to 10.1 for 10 seconds of speech with one pass; the plan's stop line is 4 | **Go, on the processor only and with limits** |

## In front

| | iPhone | iPad | Mac |
|---|---|---|---|
| App memory limit | 3376 | 5120 | |
| Highest memory, graphics chip | 170 | 191 | 263 |
| Highest memory, processor only | 336 | 337 | |
| First load, graphics chip | 19.6 | 7.3 | |
| Later load, graphics chip | 3.8 | 0.1 | 0.2 |
| Load, processor only | 0.1 to 1.4 | 0.1 to 0.8 | |

The engine reads the model from the file without copying it, so those pages do not count towards the limit. They still need real memory, and the system can drop them and read them again.

| Speech | iPhone, graphics | iPhone, processor | iPad, graphics | iPad, processor | Mac |
|---|---|---|---|---|---|
| 5 s | 0.8 | 3.3 | 0.4 | 1.6 | 0.3 |
| 10 s | 1.5 | 6.6 | 0.7 | 3.4 | 0.5 |
| 30 s | 5.9 | 20.6 | 2.1 | 10.7 | 1.3 |
| 60 s | 13.6 | 46.1 | 4.2 | 25.4 | 2.8 |

Twenty dictations of 10 seconds in a row on the graphics chip stayed level: about 2.0 each on the iPhone and 0.7 on the iPad. The iPhone's first one alone took 1.5. It already reported "serious" heat before this run, after the model copy and while charging, so its times are for a warm phone. The iPad stayed "nominal".

## In the background

Another app was in front, and the trial kept itself awake by playing silence mixed with other sound.

- **The graphics chip is refused on both.** Every run failed at once with `kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted`, including a model loaded while in the background. On both, the same loaded model stays broken after the app returns to the front, and works after a reload, which takes 0.1. On the iPhone, 10 seconds of speech then took 1.4 on the graphics chip.
- **The processor works, at nearly the same speed on the iPad.**

| Speech, processor only, in the background | iPhone | iPad |
|---|---|---|
| 5 s | 3.3 | 1.6 |
| 10 s | 9.7 | 3.3 |
| 30 s | 32.1 | 12.0 |
| 60 s | 62.0 | 25.5 |

- **Listening without a break gets the app closed.** It was closed twice on the iPhone and once on the iPad, after 46 to 117 seconds in the background. The system reports name the rule: more than 80% processor use over 60 seconds.
- **At a normal speaking pace the iPad passed.** Speak 10 seconds, listen once, 8 times; speak 10 seconds, listen twice, 8 times; speak 30 seconds, listen twice, 4 times. All 20 finished in two separate runs of 6 minutes each, with steady times and no heat. When the silence stopped, the app froze within 2 seconds, so it really was living in the background.
- **At the same pace the iPhone finished all 20 too,** in one run of 9 minutes, with no closure and no new system report. It was charging, at 70% battery when it started.

| iPhone, processor only, at a normal pace | Runs | First | Last | Shortest to longest |
|---|---|---|---|---|
| 10 s, one pass in Arabic | 8 | 4.8 | 5.6 | 4.8 to 10.1 |
| 10 s, two passes | 8 | 10.8 | 9.2 | 7.1 to 10.8 |
| 30 s, two passes | 4 | 28.0 | 28.6 | 28.0 to 38.2 |

- **Heat on the iPhone:** "nominal" at the start, "fair" after 80 seconds, "serious" from 155 seconds to the end. The times moved up and down but did not keep growing.
- **Memory on the iPhone:** highest 175 with 10-second clips and 331 with 30-second clips, of 3376. The system sent three memory warnings in the first 100 seconds and did not close the app.

## Words against the Mac

The same words as the Mac in every completed run: both devices, graphics chip and processor, front and background, all four clips, both passes. This compares the engine on the same clips. The Mac app's cutting of speech into pieces was not included.

## What to do next

1. **In the app:** use the graphics chip, and reload the model whenever a run fails after a trip to the background.
2. **From the keyboard on the iPad:** load Cohere on the processor. One Arabic pass takes 1.5 for 10 seconds of speech; two take 3.3. Keep long recordings in pieces and leave rests, because of the 80% rule.
3. **From the keyboard on the iPhone:** keep TinyASR inside the keyboard. Let Cohere listen again when the app is next in front.
4. **If the iPhone must have Cohere from the keyboard,** try in this order: the Q4 file of the same model (1.4 GB, Apache 2.0) on the processor, then Cohere Nano, also Apache 2.0. Nano lost 29 lines against 10 for Cohere 2B in [Ehki's listener check](../../docs/research/2027-01-01-listener-check.md). A Core ML version of Nano exists and might use the Neural Engine in the background. None of these was tried.
5. **Another route for the iPad, not tried:** Apple allows graphics work in the background for a long task the user starts, with [a special permission](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.gpu). An Apple engineer says on [the developer forum](https://developer.apple.com/forums/thread/797538) that it works on iPads with M3 or newer and on no iPhone, and that there is no official list. It needs a new capability on the Apple account, and it may not suit short dictations.

## Not proven

- The iPhone's paced background run more than once, off the charger, or for longer than 9 minutes.
- A real microphone session. Silence playback needs no permission and uses almost no processor. A microphone session has to begin in front, shows the orange dot, can be interrupted by calls, and shares the processor with recording. The first trial showed that a 5-minute microphone session survives in the background, with TinyASR.
- The hand-over itself from the keyboard to Cohere, real voices, and noise.
- A heavy app in front, a locked screen, low battery, or older devices.
- A first load after a restart. The file had just been copied, so part of it was probably still in memory.
- How the system counts processor use. The app's own count is several times higher than the one in the system reports, so the safe pace comes from tests, not from a formula.
- Heat. The iPhone was already warm when the runs in front started, and twenty back-to-back dictations on the processor were never completed, because the system closes the app first.

## Found on the way

The engine stops with an error if the app exits while a model is still loaded on the graphics chip. It happened only on exit, after the results were saved. Free the model first.
