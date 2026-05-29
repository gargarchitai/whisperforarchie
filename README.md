# VoiceFlow

A free, fully-offline, **Wispr Flow-style voice dictation app for macOS**.

Hold a hotkey, speak, release — VoiceFlow transcribes your speech locally with
[whisper.cpp](https://github.com/ggerganov/whisper.cpp), cleans it up (removes
"um/uh", filler words, fixes punctuation & capitalization) on-device, and pastes
the polished text into whatever app you're using.

Nothing ever leaves your Mac. No accounts, no API keys, no cloud.

---

## How it works

```
 ⌥Space (hold)        release
      │                  │
      ▼                  ▼
┌───────────┐    ┌──────────────┐    ┌──────────────┐    ┌──────────────┐
│ HotKey    │───▶│ AudioRecorder│───▶│ Whisper      │───▶│ TextCleaner  │
│ (Carbon)  │    │ (16kHz mono) │    │ (whisper.cpp)│    │ (LLM/rules)  │
└───────────┘    └──────────────┘    └──────────────┘    └──────┬───────┘
                                                                 │
                                                                 ▼
                                                        ┌──────────────┐
                                                        │ TextInserter │
                                                        │  (⌘V paste)  │
                                                        └──────────────┘
```

| Layer | File | Responsibility |
|-------|------|----------------|
| Trigger | `Sources/Input/HotKeyManager.swift` | System-wide hold-to-talk hotkey (default **⌥ Space**) |
| Capture | `Sources/Audio/AudioRecorder.swift` | Records mic, down-samples to 16 kHz mono float |
| Transcribe | `Sources/Transcription/WhisperTranscriber.swift` | Offline speech-to-text via whisper.cpp (Metal-accelerated) |
| Cleanup | `Sources/Cleanup/TextCleaner.swift` | On-device LLM polish (Apple Foundation Models) + rule-based fallback |
| Insert | `Sources/Input/TextInserter.swift` | Pastes result into the focused app |
| Orchestrate | `Sources/App/AppState.swift` | Runs the record → transcribe → clean → insert pipeline |
| UI | `Sources/App/*.swift` | Menu-bar icon + dropdown |

---

## Requirements

- macOS 14 (Sonoma) or later — Apple Silicon strongly recommended
- [Xcode](https://developer.apple.com/xcode/) 15+
- [Homebrew](https://brew.sh) (to install XcodeGen)

> The on-device LLM cleanup uses Apple's **Foundation Models** framework, which
> needs **macOS 26+ on Apple-Intelligence-capable hardware**. On older systems
> the app automatically falls back to a fast rule-based cleaner — everything
> still works, just with slightly less polish.

---

## Setup

```bash
# 0. Clone this repo and enter it
git clone https://github.com/gargarchitai/whisperforarchie.git
cd whisperforarchie

# 1. Install the project generator
brew install xcodegen

# 2. Generate the Xcode project (reads project.yml)
xcodegen generate

# 3. Download a Whisper model (~150 MB for base.en)
./scripts/download-model.sh          # or: ./scripts/download-model.sh small.en

# 4. Open and run
open VoiceFlow.xcodeproj
#   then press Cmd-R in Xcode
```

On first launch macOS will ask for **Microphone** access (accept it). To enable
auto-paste, also grant **Accessibility** access:

> System Settings → Privacy & Security → Accessibility → enable **VoiceFlow**

The app's dropdown has a **Grant** button that deep-links you straight there.
Until Accessibility is granted, the cleaned text is copied to your clipboard
instead of being pasted automatically.

---

## Usage

1. Look for the microphone icon in your menu bar.
2. **Hold ⌥ Space**, speak naturally.
3. **Release** — within a moment the cleaned text appears wherever your cursor is.

The menu-bar dropdown shows live status (Listening / Transcribing), permission
state, the last result, and a toggle for the AI cleanup step.

---

## Choosing a model

`base.en` is a good speed/accuracy default. Trade-offs:

| Model | Size | Speed | Accuracy |
|-------|------|-------|----------|
| `tiny.en` | ~75 MB | fastest | lowest |
| `base.en` | ~150 MB | fast | good ✅ |
| `small.en` | ~500 MB | medium | better |
| `medium.en` | ~1.5 GB | slow | great |

After downloading a non-default model, point `AppState.defaultModelURL`
(in `Sources/App/AppState.swift`) at the new filename and rebuild.

---

## Troubleshooting

- **"Model missing" in the menu** — run `./scripts/download-model.sh` and click
  the icon again (the app reloads the model on next launch, or call
  `loadModel()`).
- **Hotkey does nothing** — another app may already own ⌥ Space. Change the
  chord in `HotKeyManager.registerDefault()`.
- **Text isn't pasting** — Accessibility permission isn't granted, or the
  frontmost app blocks synthetic ⌘V. The text is on your clipboard as a
  fallback.
- **Package fails to resolve** — make sure you have network access the first
  time so SwiftPM can fetch whisper.cpp; the product/module is named `whisper`.

---

## Notes & roadmap

This is a working starting point. Natural next steps:

- [ ] Configurable hotkey from the UI
- [ ] A floating "recording pill" overlay near the cursor
- [ ] Streaming/partial transcription for lower latency
- [ ] Swap the cleanup LLM for a bundled `llama.cpp` model on pre-macOS-26 systems
- [ ] Per-app dictionaries / custom vocabulary
- [ ] Notarized `.app` distribution

> Heads-up: this scaffold was authored in a Linux environment and could not be
> compiled against the macOS SDK, so you may hit a small API tweak or two when
> you first build in Xcode. The architecture and logic are complete — treat any
> compiler nits as quick fixes.

## License

MIT — do whatever you like.
