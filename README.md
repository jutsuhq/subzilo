<div align="center">

![Subzilo](docs/assets/hero-banner.jpg)

**Subzilo is a free, open-source auto captions app and subtitle generator for iPhone.** It transcribes your video on device with Whisper, times every word to your voice and burns animated captions into a 9:16 video up to 4K. No watermark, no account, no upload, no minute limits.

[![Download on the App Store](https://img.shields.io/badge/App%20Store-Download-a3e635?style=for-the-badge&logo=apple&logoColor=black)](https://apps.apple.com/app/id6843301688)

[Website](https://jutsustudio.com/subzilo/) · [Quick start](#quick-start) · [Screenshots](#screenshots) · [Features](#what-it-does) · [FAQ](#faq) · [Build from source](#build-from-source)

[![License: MIT](https://img.shields.io/badge/License-MIT-4f46e5.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-iOS%2017%2B-000000?logo=apple&logoColor=white)](#at-a-glance)
[![Built with SwiftUI](https://img.shields.io/badge/built%20with-SwiftUI-F05138?logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![On device: WhisperKit](https://img.shields.io/badge/on%20device-WhisperKit-a3e635)](https://github.com/argmaxinc/WhisperKit)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](#contributing)

</div>

---

## At a glance

| | |
|---|---|
| Platform | iPhone, iOS 17 or later |
| Website | [jutsustudio.com/subzilo](https://jutsustudio.com/subzilo/) |
| Price | Free. No subscription, no in-app purchases, no ads |
| Speech recognition | On device: OpenAI Whisper through [WhisperKit](https://github.com/argmaxinc/WhisperKit) on the Neural Engine. 99 languages, detected automatically |
| Models | **Lite** (Whisper base, 151 MB) or **Turbo** (Whisper large-v3 turbo, 631 MB), downloaded once from Hugging Face and checked by SHA-256 |
| Input | A video up to 3 minutes from Photos or Files |
| Output | A 9:16 MP4 with burned-in captions at 720p, 1080p or 4K, plus an SRT file |
| Network | Only the one-time model download. Captioning works in airplane mode |
| License | MIT |

## Screenshots

Real screens from the app, running on an iPhone simulator.

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/assets/ui-01-onboarding.jpg" alt="Subzilo onboarding: auto captions app for iPhone that styles subtitles for Reels, Shorts and TikTok" width="200"><br><sub><b>Onboarding.</b> One clip in, a finished video out.</sub></td>
    <td align="center" width="25%"><img src="docs/assets/ui-02-onboarding-2.jpg" alt="Subzilo feature list: edit words, trim the clip, add text, on-device processing, SRT export" width="200"><br><sub><b>What you get.</b> Word timing, 11 styles, 9:16 framing.</sub></td>
    <td align="center" width="25%"><img src="docs/assets/ui-03-home.jpg" alt="Subzilo home screen with saved caption projects stored on the iPhone" width="200"><br><sub><b>Projects.</b> Kept on the phone, re-export any time.</sub></td>
    <td align="center" width="25%"><img src="docs/assets/ui-04-transcribing.jpg" alt="On-device Whisper speech-to-text transcribing a video offline" width="200"><br><sub><b>Transcribing.</b> Whisper runs on device, offline.</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/ui-05-word-actions.jpg" alt="Word-by-word karaoke captions with a word menu to edit, retime, recolor, split or delete" width="200"><br><sub><b>Edit any word.</b> Text, timing, color, split, delete.</sub></td>
    <td align="center"><img src="docs/assets/ui-06-timing.jpg" alt="Caption timing editor that moves a word's start and end in 50 ms steps" width="200"><br><sub><b>Timing.</b> Move a word's start and end in 50 ms steps.</sub></td>
    <td align="center"><img src="docs/assets/ui-07-style.jpg" alt="Caption style editor with presets, 16 fonts, size and text colors" width="200"><br><sub><b>Style.</b> Presets, 16 fonts, size and colors.</sub></td>
    <td align="center"><img src="docs/assets/ui-08-style-2.jpg" alt="Caption highlight, background, shadow, outline, glow, letter case and position settings" width="200"><br><sub><b>Fine-tune.</b> Highlight, background, effect, words on screen.</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/ui-09-presets.jpg" alt="Animated caption presets: Hype, Punch, Neon, Comic, Story and Minimal" width="200"><br><sub><b>Presets.</b> Karaoke, Bold Box, Pop, Neon, Hype and more.</sub></td>
    <td align="center"><img src="docs/assets/ui-10-trim.jpg" alt="Trim and split a video clip into segments on a waveform timeline" width="200"><br><sub><b>Trim.</b> Split at the playhead, delete what you don't need.</sub></td>
    <td align="center"><img src="docs/assets/ui-11-safe.jpg" alt="Safe-zone guides that keep captions clear of Reels, Shorts and TikTok buttons" width="200"><br><sub><b>Safe zones.</b> Keep text clear of app buttons.</sub></td>
    <td align="center"><img src="docs/assets/ui-12-export.jpg" alt="Export a 9:16 video with burned-in captions in 720p, 1080p or 4K plus an SRT subtitle file, no watermark" width="200"><br><sub><b>Export.</b> 720p to 4K, plus SRT, no watermark.</sub></td>
  </tr>
</table>

## Why Subzilo

Most caption apps upload your clip to a server, count your minutes and stamp a watermark on the result unless you pay. Subzilo does the whole job on the phone.

- **Your video stays on your phone.** Whisper runs on the Neural Engine. There is no Subzilo server, no account and no analytics, so there is nothing to upload to.
- **Free, with no catch.** No watermark, no minute counter, no subscription, no "Pro" export.
- **Every word on time.** Captions are timed per word, so the active word lights up as it is spoken. Fix a word's spelling or move its start and end with a timing scrubber, in 50 ms steps or by drag.
- **Looks like the feed.** Eleven presets from Karaoke and Bold Box to Neon, Comic and Hype, sixteen fonts, and full control over color, highlight, background, outline or glow, case and position.
- **Made for vertical video.** Safe-area guides keep text clear of the Reels, Shorts and TikTok buttons, and exports fill a 9:16 frame.
- **What you see is what you export.** The live preview and the export draw captions with the same layout code, so the burned-in video matches the editor frame for frame.

## What it does

- **Transcribe** speech in 99 languages with word timestamps, fully offline once a model is installed.
- **Edit** the text of any word or phrase and adjust each word's start and end time.
- **Cut** the clip into segments on the timeline: split at the playhead and drop the parts you don't need.
- **Style** captions with presets or your own: font, size, fill and highlight colors, highlight mode (color, box, pop, reveal), line or block background, shadow, outline or glow, letter case, position and how many words show at once.
- **Export** a 9:16 H.264 video at 720p, 1080p or 4K with captions burned in, and an SRT file for YouTube or any editor.
- **Save** to Photos or share anywhere. Projects are kept on the phone so you can come back and re-export.

## Quick start

**1. Install** Subzilo from the [App Store](https://apps.apple.com/app/id6843301688), or [build it from source](#build-from-source).

**2. Pick a model.** Lite is quick and small; Turbo is slower and more accurate. The download happens once, then iOS prepares the model for the Neural Engine, which can take a few minutes the first time.

**3. Import a clip.** Choose a video up to 3 minutes. Subzilo transcribes it, opens the editor with captions already timed, and you pick a style, fix any word and tap **Export**.

## Privacy

- No backend, no account, no analytics, no ads, no tracking. The [privacy manifest](Subzilo/Resources/PrivacyInfo.xcprivacy) declares no collected data.
- The only network request is the model download from `huggingface.co`. Each file is pinned to a revision in [`models.json`](Subzilo/Resources/models.json) and verified by SHA-256 before it is installed.
- Videos, transcripts and projects stay in the app's own storage and are excluded from iCloud backup.
- Saving to Photos uses the add-only permission: Subzilo can't read your library.
- Found a vulnerability? Report it privately as described in [SECURITY.md](SECURITY.md).

## FAQ

### What is Subzilo?

Subzilo is an iPhone app that adds animated, word-by-word captions to short vertical videos. It turns speech into text on the phone with OpenAI Whisper, then burns styled subtitles into a 9:16 video for Reels, Shorts or TikTok and can also save an SRT file.

### Is Subzilo free?

Yes. It is free on the App Store and open source under the MIT License. There is no subscription, no in-app purchase, no ads and no "Pro" export.

### Does Subzilo add a watermark?

No. Exported videos have no watermark at any resolution, including 4K.

### Does Subzilo work offline?

Yes. After the one-time model download, transcription, editing and export all run on the iPhone, in airplane mode too.

### Is my video uploaded anywhere?

No. Subzilo has no server and no account. The video, the transcript and the project stay in the app's own storage on your phone.

### Which languages does it support?

The Whisper models cover 99 languages, and the spoken language is detected automatically. Accuracy is best for widely spoken languages such as English, Spanish, German, French, Portuguese and Russian.

### How accurate are the captions?

Accuracy is that of OpenAI Whisper. **Lite** (Whisper base, 151 MB) is fast and good for clear speech. **Turbo** (Whisper large-v3 turbo, 631 MB) is slower and more accurate with accents, noise and fast talk. Any word can be fixed by hand, and its timing moved in 50 ms steps.

### Can I export an SRT subtitle file?

Yes. Turn on **SRT file** in the export sheet to get a standard `.srt` with phrase timings, ready for YouTube, Premiere Pro, DaVinci Resolve or Final Cut Pro. Turn off **Captions on video** to get a clean video plus the SRT.

### Which caption styles are there?

Eleven presets: Karaoke, Clean, Bold Box, Pop, Type, Punch, Hype, Neon, Comic, Story and Minimal. Each can be changed: 16 fonts, size, fill and highlight colors, highlight mode (color, box, pop, reveal), line or block background, shadow, outline or glow, letter case, position, and one to three words or a whole phrase on screen.

### What video length and resolution does it support?

Clips up to 3 minutes from Photos or Files. The output is a 9:16 H.264 MP4 at 720p, 1080p or 4K (2160 x 3840).

### Which iPhones are supported?

Any iPhone on iOS 17 or later. Whisper runs on the Neural Engine, so newer iPhones transcribe faster. Turbo needs more memory and suits recent models best.

### Is there an Android or web version?

No. Subzilo is iPhone only.

## Build from source

Requirements: macOS with Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Subzilo.xcodeproj
```

Run the `Subzilo` scheme on an iPhone simulator or, after choosing your team in Signing & Capabilities, on your iPhone. Tests:

```bash
xcodebuild test -project Subzilo.xcodeproj -scheme Subzilo \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

The bundled demo clip lets you try the editor before any model is downloaded. Debug launch arguments for screenshots and pipeline checks are in [CONTRIBUTING.md](CONTRIBUTING.md#debug-launch-arguments).

## How it works

```
Subzilo/
  Core/
    ModelStore.swift          model manifest, resumable download, SHA-256 check, install
    SpeechEngine.swift        WhisperKit transcription, word timestamps, phrases, waveform
    Project.swift             Codable project, phrases, words and caption style
    ProjectStore.swift        projects on disk, import checks, thumbnails, revisions
    CaptionLayout.swift       measured lines, word rects, the active word at a time
    TextLayer.swift           Core Text drawing shared by preview and export
    CaptionCompositor.swift   custom AVVideoCompositing that burns captions into frames
    VideoExporter.swift       9:16 composition, export presets, SRT, Photos
    SRT.swift                 SRT formatter
    AppState.swift            navigation and the one long-running operation at a time
  Views/                      SwiftUI screens: onboarding, home, model setup, editor, export
  Resources/                  fonts, demo clip, models.json, privacy manifest
SubziloTests/                 SRT, layout, active word, segments, styles, export status
```

Export uses a custom `AVVideoCompositing` that draws the same `CaptionLayout` as the live preview with Core Text, instead of `AVVideoCompositionCoreAnimationTool`, so the output is deterministic on device and in the simulator.

## Contributing

Issues and PRs are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup, tests and code rules, and keep the app's promises: on device, free with no catch, minimal copy.

## Credits

- [WhisperKit](https://github.com/argmaxinc/WhisperKit) by Argmax runs Whisper on the Neural Engine, under the MIT License.
- [Whisper](https://github.com/openai/whisper) models by OpenAI, under the MIT License, in the Core ML builds published by [Argmax](https://huggingface.co/argmaxinc/whisperkit-coreml).
- Caption fonts, used unmodified: Anton, Archivo Black, Bangers, Bebas Neue, Geist, Geist Mono, Instrument Serif, Montserrat, Pacifico, Poppins and TikTok Sans under the [SIL Open Font License 1.1](LICENSES/OFL-1.1.txt); Luckiest Guy and Permanent Marker under the [Apache License 2.0](LICENSES/Apache-2.0.txt).
- The demo clip is an AI-generated portrait of a fictional person with a synthesized voiceover.

## License

[MIT](LICENSE) © Subzilo contributors
