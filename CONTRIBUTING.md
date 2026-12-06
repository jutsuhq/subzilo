# Contributing

Issues and pull requests are welcome. For anything larger than a small fix, open an issue
first so we can agree on the approach.

## Setup

Requirements: macOS with Xcode 27 (iOS 17+ SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Subzilo.xcodeproj
```

`Subzilo.xcodeproj` is generated from `project.yml` and is not committed: change targets,
settings and packages in `project.yml`, then run `xcodegen generate` again.

To run on a device, set your own team in Xcode (Signing & Capabilities) or change
`DEVELOPMENT_TEAM` in `project.yml` locally.

## Tests

```bash
xcodebuild test -project Subzilo.xcodeproj -scheme Subzilo \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Any recent iPhone simulator works. The tests cover SRT output, caption layout, the active
word at a given time, segment splitting, style decoding and the export status of a project.

## Debug launch arguments

Used for screenshots and pipeline checks; they have no UI. Add them in the scheme's
Run › Arguments, or pass them to `xcrun simctl launch`:

- `-screen onboarding | home | model | ready | editor` opens a screen directly
- `-autodownload` selects the Lite model and starts the download
- `-autotranscribe` downloads Lite if needed, transcribes the bundled demo and opens the editor
- `-autoexport` with `-autotranscribe`, also renders the demo and writes MP4 + SRT

```bash
xcrun simctl launch --terminate-running-process booted com.subzilo.app \
  -screen home -autotranscribe -autoexport
```

## Principles

Keep the app's promises in every change:

- **On device.** No server of ours, no account, no analytics. Nothing leaves the phone
  except the model download.
- **Free, no catch.** No watermark, no minute limits, no paywall.
- **Minimal copy.** Screens carry labels and actions, not marketing text.

## Pull requests

- One change per PR, with a short description of what and why.
- Run the tests, and attach before/after screenshots for UI changes.
- Comments in code explain what the code cannot say (an invariant, a workaround and its cause),
  not what changed.
