# EasyWisper

A local, on-device dictation app for macOS — a lightweight take on OpenSuperWhisper.
Hold a global hotkey, speak, release, and your transcribed text is pasted into whatever
app you're in. All transcription runs locally via **whisper.cpp v1.9.1 with the Metal
(GPU) backend**; nothing leaves your machine.

## Features (MVP)

- **Hold-to-record hotkey** — hold a modifier key (default **Right ⌘**) anywhere, speak, release.
- **Local Whisper transcription** — downloadable ggml models (tiny/base/small, English or multilingual).
- **Auto-paste** — transcript is pasted into the focused app (or copied to clipboard if Accessibility isn't granted).
- **Menu-bar app** — status, model picker + download, microphone selection, hotkey/language settings.
- **Translate to English** and **language selection** (auto-detect by default).

## Requirements

- Apple Silicon Mac, macOS 14+
- **Full Xcode** installed (for the macOS SDK). The `Makefile` points at `/Applications/Xcode.app`.
- The Metal-enabled `Frameworks/whisper.xcframework` is committed to the repo, so a normal
  build needs nothing extra. To rebuild it from source (e.g. to bump the whisper.cpp version),
  install cmake (`brew install cmake`) and run `./scripts/build-whisper-xcframework.sh`.

## Build & Run

```sh
make run        # builds EasyWisper.app and launches it (icon appears in the menu bar)
```

Other targets:

```sh
make app        # just build the .app bundle
make debug-run  # run the inner binary so logs stream to the terminal
make clean      # remove build artifacts
```

> The app has no Dock icon — look for the **microphone icon in the menu bar** (top-right).
> Click it to open the control panel.

## First-run permissions

macOS requires three permissions. The control panel shows buttons to grant each one; you can
also enable them manually in **System Settings ▸ Privacy & Security**:

| Permission | Why | Pane |
|---|---|---|
| **Microphone** | Record your voice | Privacy ▸ Microphone |
| **Input Monitoring** | Detect the global hotkey | Privacy ▸ Input Monitoring |
| **Accessibility** | Auto-paste the transcript (⌘V) | Privacy ▸ Accessibility |

After granting Input Monitoring or Accessibility you may need to click **Refresh** in the panel
(or relaunch). If Accessibility is off, transcripts are copied to the clipboard instead of pasted.

## Usage

1. Open the menu-bar panel, pick a **Model**, and click **Download** (base.en is a good start, ~142 MB).
2. Grant the permissions above.
3. Hold your **hotkey** (default Right ⌘) anywhere, speak, then release. The text is transcribed
   locally and pasted at your cursor. You can also click **Record** in the panel to toggle manually.

## How it works

- **Audio** — `AVAudioEngine` captures the mic and `AVAudioConverter` downsamples to 16 kHz mono Float32.
- **Hotkey** — a listen-only `CGEvent` tap watches modifier key up/down globally.
- **Transcription** — whisper.cpp v1.9.1 runs the ggml model on-device on the **Metal (GPU)**
  backend (`use_gpu = 1`, embedded metal shader library). Wrapped via a thin C-API layer.
- **Paste** — the text is placed on the pasteboard and a synthetic ⌘V is posted to the focused app.

Models are stored in `~/Library/Application Support/EasyWisper/Models/`.
Settings persist in `UserDefaults`.

## Project layout

```
Sources/EasyWisper/
  EasyWisperApp.swift        # @main, MenuBarExtra scene
  AppDelegate.swift          # accessory activation, bootstrap
  AppState.swift             # controller: record → transcribe → paste pipeline + settings
  Audio/
    AudioRecorder.swift      # mic capture → 16 kHz mono frames
    AudioDevices.swift       # CoreAudio input-device enumeration
  Input/
    HotkeyManager.swift      # global hold-to-record CGEvent tap
    TextInjector.swift       # pasteboard + synthetic ⌘V
  Transcription/
    TranscriptionService.swift  # whisper.cpp C-API wrapper (Metal)
    WhisperLanguage.swift       # language codes for the picker
    ModelManager.swift          # model catalog + download w/ progress
  Support/Permissions.swift  # mic / input-monitoring / accessibility
  UI/PopoverView.swift       # the menu-bar control panel
```
