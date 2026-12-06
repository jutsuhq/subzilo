<div align="center">

![Subzilo](docs/assets/hero-banner.jpg)

**Subzilo is a free, open-source auto captions app for iPhone.** It transcribes your video on device with Whisper, times every word to your voice and burns animated captions into a 9:16 video up to 4K. No watermark, no account, no upload, no minute limits.

[![Download on the App Store](https://img.shields.io/badge/App%20Store-Download-a3e635?style=for-the-badge&logo=apple&logoColor=black)](https://apps.apple.com/app/id6843301688)

[Quick start](#quick-start) · [Features](#what-it-does) · [Privacy](#privacy) · [Build from source](#build-from-source)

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
| Price | Free. No subscription, no in-app purchases, no ads |
| Speech recognition | On device: OpenAI Whisper through [WhisperKit](https://github.com/argmaxinc/WhisperKit) on the Neural Engine. 99 languages, detected automatically |
| Models | **Lite** (Whisper base, 151 MB) or **Turbo** (Whisper large-v3 turbo, 631 MB), downloaded once from Hugging Face and checked by SHA-256 |
| Input | A video up to 3 minutes from Photos or Files |
| Output | A 9:16 MP4 with burned-in captions at 720p, 1080p or 4K, plus an SRT file |
| Network | Only the one-time model download. Captioning works in airplane mode |
| License | MIT |

## Screenshots

<table>
  <tr>
    <td><img src="docs/assets/screen-1-auto-captions.jpg" alt="Subtitles appear automatically: the editor with word-timed captions over a talking-head clip" width="260"></td>
    <td><img src="docs/assets/screen-2-styles.jpg" alt="Viral caption styles in one tap: the style presets" width="260"></td>
    <td><img src="docs/assets/screen-3-custom-style.jpg" alt="Design your own caption style: font, colors, highlight and effects" width="260"></td>
  </tr>
  <tr>
    <td><img src="docs/assets/screen-4-export-4k.jpg" alt="Export in 4K with no watermark: the export sheet" width="260"></td>
    <td><img src="docs/assets/screen-5-edit-words.jpg" alt="Fix any word and its timing: the word editor and timing scrubber" width="260"></td>
    <td><img src="docs/assets/screen-6-offline.jpg" alt="Works offline, nothing uploaded: the model setup screen" width="260"></td>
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
