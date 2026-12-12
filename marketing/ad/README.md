# FitForMe Instagram ad

A 15-second vertical (9:16) ad for Instagram Reels and Stories, made in code from one timeline, with two
openings to test and a 6-second cut for Stories. The plan behind it is [docs/AD_PLAN.md](../../docs/AD_PLAN.md).

`index.html` is the whole ad: `renderFrame(frame, variant)` sets every element from the frame number alone (no
timers, CSS animation or unseeded randomness), so a frame always gives the same picture. A headless Chrome steps
through it and ffmpeg encodes the frames.

## The story

It says what the app is on the first frame, with the sound off, and then shows it in two steps. A plain phone
drawn in the page (not an iPhone: no island, notch, buttons or camera) stands in the same place through beats 1
to 3, its lower part tucked into a pocket of the paper; only its screen changes.

| Frames | Beat |
|---|---|
| 0-89 | Cream. The headline, whole from frame 0, and the phone on the Closet screen with four loose pieces around it. The pieces go into the phone (15, 23, 30, 38); at 45 the screen turns to Today, showing the outfit they make. |
| 90-194 | Butter. "1. Photograph your clothes." / "Three pieces are enough to start." The photo of the jacket on the bed lands over the phone (105), becomes the clean cut-out (135) and drops onto the denim jacket's tile in the Closet grid (150), which gets a loop. |
| 195-329 | Sage. "2. Get an outfit every day." / "Picked for today's weather." Today from its top; the loop lands on the weather row at 225. From 264 the screen scrolls down in stepped poses (264, 266, 268; the loop leaves with the first) and arrives on the outfit at 270, the same view as beat 1 from 45, with a burst beside the phone. A slow push-in throughout. |
| 330-449 | Cream. The end card: the logo hits at 345, then "FitForMe" (352), "Outfits from clothes you own" (359), and on 366 together: "Free to download", Apple's "Download on the App Store" badge (96 px high, centred) and Apple's trademark line in two lines; the four pieces along the bottom at 367, 375, 382 and 390. The badge just appears, at full size and upright: Apple's rules allow no animation, tilt or effect on it, so it also sits above the paper grain. |

"Sequences shortened." is on screen from frame 0 in beat 1. In beats 2 and 3 it arrives with the headline, six frames after the cut, once the wipe has finished; the incoming phone is already visible during those six frames.

## Commands

Needs Node 22.12 or newer, ffmpeg and Google Chrome at `/Applications/Google Chrome.app` (set `CHROME_PATH` for
another place). `npm install` fetches the three packages in `package.json` and puppeteer-core's own dependencies
(pinned in `package-lock.json`); no browser is downloaded.

```bash
cd marketing/ad
npm install       # puppeteer-core and the two fonts
npm run audio     # out/track.wav (15 s) and out/track-6s.wav (6 s)
npm run render    # frames, the three videos and the contact sheets (about 3 minutes)
npm run check     # the files' format, timing and decoding, no edit lists, and the safe area on every frame
```

`SCALE=1.3333333 npm run render` renders the same layout at 1440x2560 (then run the check with the same
`SCALE`).

What comes out, in `out/` (ignored by git):

| File | What |
|---|---|
| `fitforme-ad-a.mp4` | 15 s, opening A: "The app that picks outfits from your own clothes." |
| `fitforme-ad-b.mp4` | 15 s, opening B: "Nothing to wear? This app dresses you from your closet." (only frames 0-95 differ: beat 1 and the wipe out of it) |
| `fitforme-ad-6s.mp4` | 6 s for Stories: beat 1 of opening A to frame 74 (the outfit is on the screen from 45), then the end card (the same end card; "Free to download", the badge and the trademark line arrive together on frame 111 and stay up for the last 2.3 s) |
| `sheet-a.jpg` | opening A, one frame every half second, for review |
| `sheet-b.jpg` | opening B's beat 1, one frame every 8 |

The videos are H.264 (High, level 4.2 at 1080x1920, 5.1 at 1440x2560; yuv420p, 30 fps constant) with AAC stereo
at 48 kHz, 192 kb/s, the index at the front (`+faststart`) and no edit list, which Meta rejects. The check proves
these from the files, along with exact durations, frame times on a 1/30 s grid from 0, and a clean decode of both
streams. Without an edit list, the AAC encoder's 1024-sample priming plays, so the sound runs about 21 ms behind
the picture; that is too little to notice, and is left as it is.

Instagram's buttons cover the top 14%, the bottom 35% and 6% at each side. On every frame of all three videos the
check measures the elements marked in `index.html`: the ad's own words, the logo, and a box over the point of each
app beat while it can be seen whole and settled: the outfit collage (45-89 in beat 1, 270-329 in beat 3), the
denim jacket's tile (152-194, once the cut-out has left it) and the weather row (225-263, until the screen
scrolls). A point goes off at the cut that starts a wipe over it. They must lie inside the safe area, no two lines
of words may overlap, and no picture may cover a word. Apple's badge is held to the safe area too, and nothing else,
words or pictures, may enter its clear space: a quarter of its height (24 px) on every side, as Apple's guidelines
ask. The check does not look at text inside the app captures. It first proves it can fail, on four planted
mistakes, one per rule.

## Where everything comes from

| What | Source | Rights |
|---|---|---|
| App screens | `assets/captures/*.png`: real captures of the app on its demo data. `closet.png` is the App Store screenshot `docs/store/screenshots/6.9-inch/4-closet.png`, made by `make screenshots`. The `outfit-*.png` captures are kept for a swap beat, which this cut doesn't use | ours |
| Clothing cut-outs | `FitMe/DemoData/Images/demo-*.png` (used in place) | ours: generated product photos, cut out by the app; see "Demo closet is menswear with AI-generated product photos" (2026-11-06) in `docs/DECISIONS.md` |
| Jacket on the bed, its studio photo | `FitMe/Resources/Assets.xcassets/Example*.imageset` (used in place) | ours: the app's first-photos example; `docs/HANDOFF.md` notes the jacket photo is generated and the studio photo is the app's own result |
| App Store badge | `assets/badge/download-on-the-app-store.svg`: Apple's black "Download on the App Store" badge, from developer.apple.com/app-store/marketing/guidelines | Apple's artwork, used under Apple's App Store marketing guidelines, unmodified: shown at its own proportions, upright, with no effect, and with the credit line Apple gives for use outside the U.S. |
| Logo | `FitMe/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png`, the same artwork as `Logo.imageset` at a size that stays sharp | ours |
| Newsreader (headlines) | npm `@fontsource-variable/newsreader`, loaded from `node_modules` | SIL Open Font License 1.1 |
| Inter (small print, the lines under the steps) | npm `@fontsource-variable/inter`, loaded from `node_modules` | SIL Open Font License 1.1 |
| Music and sounds | made in code by `audio.js`: an original 120 BPM groove, paper "thwips" and an end hit | ours |
| puppeteer-core | npm, drives the installed Chrome | Apache 2.0 |

## Still a stand-in

- **The music.** `audio.js` makes a plain original beat so the cut has sound. The real ad needs a track from
  Meta's Sound Collection or one with paid-ad rights (see the plan).
