# EchoMinutes (iOS / iPadOS 17+ · Android · Windows · Desktop Web Console)

**[简体中文](README.md) | English**

[![Build unsigned IPA](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-unsigned-ipa.yml/badge.svg)](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-unsigned-ipa.yml)
[![Build Android APK](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-android-apk.yml/badge.svg)](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-android-apk.yml)
[![Build Windows Native EXE](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-windows-exe.yml/badge.svg)](https://github.com/Harward-Hau/EchoMinutes/actions/workflows/build-windows-exe.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-0f766e.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-iOS%20%2F%20Android%20%2F%20Windows%20%2F%20Web-4b45c7.svg)](#)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-f05138.svg)](#)
[![Kotlin](https://img.shields.io/badge/Kotlin-2.0%2B-7f52ff.svg)](#)
[![MDUI](https://img.shields.io/badge/MDUI-2.1-0f766e.svg)](#)

A cross-platform recording & meeting-notes app: **native iOS / iPadOS (SwiftUI) + native Android (Kotlin / Jetpack Compose / Material 3) + native Windows desktop (C# / .NET 8 WPF) + a desktop Web console (MDUI 2)**. It offers Chinese/English live transcription, speaker diarization, live translation, **import local audio to generate minutes**, live notes & attachments, real-time summaries, minutes templates, mind maps, AI follow-up Q&A, a cloud-space library, and dual-layout (minutes / transcript) PDF export plus Word-compatible RTF and Markdown export. All platforms share the same `meeting.json` v1 data contract and a pluggable account-sync client framework.

> Minimum OS: iOS / iPadOS 17.0 (tuned for the Dynamic Island and Liquid Glass on iPhone 14 Pro Max / iOS 17.6); Android 8.0 (API 26)+; Windows 10 / 11 (64-bit, single-file self-contained exe, no .NET installation required); the desktop Web console is an offline-capable MDUI 2 app — just open `desktop/index.html`.
>
> Repository: <https://github.com/Harward-Hau/EchoMinutes> · Changelog: [CHANGELOG.md](CHANGELOG.md) · Contributing: [CONTRIBUTING.md](CONTRIBUTING.md) · Security policy: [SECURITY.md](SECURITY.md) · License: [MIT](LICENSE)

## Download (GitHub Release)

After a successful cloud build, GitHub Actions automatically publishes installers to GitHub Releases:

| Platform | File | Download |
| --- | --- | --- |
| iOS / iPadOS (unsigned IPA) | `EchoMinutes-iOS-unsigned.ipa` | [Release v1.0.0-ios](https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0-ios) |
| Android (debug APK) | `EchoMinutes-Android.apk` | [Release v1.0.0-android](https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0-android) |
| Windows (native single-file exe) | `EchoMinutes-Windows.exe` | [Release v1.0.0-win](https://github.com/Harward-Hau/EchoMinutes/releases/tag/v1.0.0-win) |

- **iOS**: the IPA is unsigned. Install it via Sideloadly or a similar Apple ID signing tool. On first launch, enable **Settings → Privacy & Security → Developer Mode** and trust the developer profile under **Settings → General → VPN & Device Management**. See [docs/INSTALL_WITHOUT_MAC.md](docs/INSTALL_WITHOUT_MAC.md).
- **Android**: allow installation from unknown sources when prompted. The debug build is signed with a debug key, so future builds can be installed over it.
- **Windows**: double-click to run (if SmartScreen warns about an unknown publisher, choose "Run anyway"). Model API keys are entered in the in-app Settings on each device and are never bundled in installers.

---

## 1. Feature Overview

| Capability | Implementation |
| --- | --- |
| Live transcription | `AVAudioEngine` capture + parallel `SFSpeechRecognizer` for zh-CN and en-US, picking the more confident result; automatic sentence segmentation after ~1.5 s pause |
| Speaker diarization | On-device acoustic features (MFCC + pitch + voicing + spectral brightness) with online clustering; live "Speaker 1/2/…" labels with renaming; best for 2–4 person meetings |
| Live translation | Current speech and committed utterances are translated (zh→en / en→zh / auto), toggleable at any time |
| Live notes | Take notes during recording; auto-saved and included in summary context |
| Attachments | PDF, TXT, Markdown, CSV, JSON, RTF and images (Vision OCR); Quick Look preview; images can be used as multimodal input |
| Real-time summary | Auto-updates every ~20 s, every 3 utterances, or on note/attachment changes; manual "Summarize now" supported |
| Minutes templates | 8 templates: General meeting, Weekly standup, Retrospective, Interview, Lecture, Design review, Training, Client visit; switching rewrites immediately |
| Mind map | Auto-generated tree map from summary headings and bullets, no extra model call required |
| AI follow-up Q&A | Ask questions grounded in summary, transcript, notes and attachments, with preset prompts (action items, email rewrite, risks, to-dos by owner) |
| Custom / AI titles | Minutes title and transcript title are independent; editing locks them as custom, "AI summarize" or clearing restores auto-titling |
| Per-meeting auto-save | Each recording writes its own folder: `meeting.json`, `minutes.md`, `transcript.md`, `audio.m4a`, `Attachments/` |
| Cloud space (local library) | Dedicated tab aggregating all recordings: full-text search, filters (all / favorites / with audio / with summary / needs cleanup), sorting, date grouping, favorites, delete confirmation, preview & playback |
| Audio playback | Built-in player on the detail page; tapping a transcript timestamp jumps to that position |
| Editable transcript | Long-press an utterance to edit text & translation; tap a speaker label to rename and sync to exports |
| Incognito mode | Deletes audio when recording ends, keeping only transcript, summary and notes |
| Export | `Minutes_<title>.pdf`, `Transcript_<title>.pdf`, combined PDF, Word-compatible RTF, Markdown, and m4a audio |
| Liquid Glass / Dynamic Glass | Custom iOS 17-compatible glass: `ultraThinMaterial` + gradient glow + specular highlight + breathing recording orb + live waveform |
| Dynamic Island / Lock Screen Live Activity | ActivityKit: timer, audio level, current live text; shows "Saved to Cloud Space" on completion |
| Multi-model | Defaults to iFLYTEK Spark X2.6; add any OpenAI-compatible endpoint (OpenAI, self-hosted gateway, local models, etc.) with streaming, vision input and custom auth |
| Optional iCloud mirror | When iCloud Documents capability is enabled, meeting folders are mirrored to iCloud Drive and missing items are pulled on launch |
| Import local audio → minutes | Pick existing audio (m4a / mp3 / wav / aac / flac / ogg, etc.), transcribe with timestamps via cloud ASR, then apply a template to generate minutes for immediate editing and export. Without ASR configured, audio is preserved and you can paste the transcript manually or summarize from notes |

---

## 2. PDF Export Layouts

PDF layout follows the reference samples provided with the requirements (one transcript, one minutes). Implementation: `EchoMinutes/Services/PDFReportRenderer.swift`.

### Transcript PDF (`原文_<title>.pdf`)
- Plain white pages, no cover, no cards, no headers/footers;
- Continuous serif paragraphs (Songti SC with system fallback);
- Each utterance starts with `[MM:SS] Speaker N: text` — monospaced timestamp, bold speaker label, text inline;
- When a translation exists, it appears indented below in smaller gray type.

### Minutes PDF (`纪要_<title>.pdf`)
- Infographic header on page 1: title, date / duration / speaker count, template and "AI Minutes" badge, blue "Meeting Summary" box, TIMELINE, three-column SECTIONS cards, and a light-red ACTION ITEMS box (with `@owner` tags);
- Followed by serif body text: bold section headings, list levels indented with `· / • / ‣ / –`, checkboxes for to-dos;
- Live notes and attachment excerpts appended at the end.

### Combined PDF (`纪要原文_<title>.pdf`)
- Minutes first, then the transcript starting on a new page with its own heading and divider.

---

## 3. Running on a Mac / Xcode

1. Copy the folder to a Mac and double-click `EchoMinutes.xcodeproj` (or run `open EchoMinutes.xcodeproj`).
2. Select the **EchoMinutes** scheme and choose your Development Team in *Signing & Capabilities* (required for device builds; bundle IDs can be changed).
3. Pick an iOS 17.0+ device or simulator and press **Run**.
4. The first recording requests Microphone and Speech Recognition permissions; you can re-enable them in system Settings if declined.
5. On a Dynamic Island iPhone (14 Pro / Pro Max and later), recording shows a live timer and waveform on the Dynamic Island and on the Lock Screen.

> **Xcode 16+** is recommended. The project uses a classic `pbxproj` and is generated by `scripts/gen_xcodeproj.py`. Re-run it after adding/removing Swift files: `python scripts/gen_xcodeproj.py`. XcodeGen is also supported: `brew install xcodegen && xcodegen generate` (`project.yml` is included).

### No Mac / No paid developer account?

You can still install it, using a **free Apple ID Personal Team**: apps expire after 7 days, up to 3 sideloaded apps per device, 10 App IDs per 7 days per 3 devices; TestFlight, Ad Hoc and iCloud capabilities are unavailable. Full walkthrough and troubleshooting: **[docs/INSTALL_WITHOUT_MAC.md](docs/INSTALL_WITHOUT_MAC.md)**. Three workable paths:

1. **Borrow a Mac with Xcode**: sign in with your free Apple ID and press Run on your iPhone (simplest).
2. **No Mac at all**: use the GitHub Actions `Build unsigned IPA` workflow (or `bash scripts/build_ipa.sh unsigned` on any Mac) to get an unsigned IPA, then sign & install from Windows using Sideloadly with your Apple ID.
3. **Rent a cloud Mac**: drive Xcode remotely, or generate the unsigned IPA and install it via Sideloadly on Windows.

> Unsigned IPAs cannot be installed by tapping them in chat or email. Avoid enterprise or shared signing services (unstable and risky for privacy). The Dynamic Island requires the Widget extension to be signed and preserved; if free signing fails on the extension, remove the extension and everything else still works.

### Cloud Build Status (verified)

This project has been compiled and packaged by GitHub Actions:

- **iOS**: built on `macos-15-intel` (Xcode 16.4) into an unsigned IPA (~1.7 MB, arm64, iOS 17.0 minimum, with `EchoMinutesWidgets.appex` embedded) and published to Release `v1.0.0-ios`;
- **Android**: built on `ubuntu-latest` with JDK 17 and Gradle 8.9 (`assembleDebug`), published as `EchoMinutes-Android.apk` to Release `v1.0.0-android`;
- **Windows**: built on `windows-latest` with the .NET 8 SDK (`dotnet publish` single-file, self-contained), published as `EchoMinutes-Windows.exe` to Release `v1.0.0-win`.

CI verifies compilation and packaging only. Real-device recording, speech recognition, Dynamic Island behavior and free-signing installation still need to be verified on a device. Core logic is covered by unit tests in `EchoMinutesTests` (Product → Test).

---

## 4. Model Configuration

### Default provider

- Provider: iFLYTEK Spark (iFLYTEK MaaS)
- Base URL: `https://maas-api.cn-huabei-1.xf-yun.com/v2`
- Endpoint: `https://maas-api.cn-huabei-1.xf-yun.com/v2/chat/completions`
- Model: `spark-x2.6`
- Auth: `Authorization: Bearer <API Key>`. Create a key at `https://maas.xfyun.cn/apikey` (usually starting with `ak-`) and make sure `spark-x2.6` is enabled.

### API keys (never committed)

This repository contains **no real API keys**. Configure them in either way:

1. Copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and set `SPARK_API_KEY = <your MaaS key>` (the file is git-ignored);
2. Or paste the key directly in **Settings → Model Providers → Spark** in the app and tap *Test connection*.

At build time `SPARK_API_KEY` is written to `SparkAPIKey` in Info.plist and moved into the system Keychain on first launch. Swift sources never hardcode keys; settings metadata and exported files never contain them. Cloud builds use the example config with an empty key — enter your own key in the app.

> Recording, live transcription, speaker diarization, the translation toggle and PDF/Markdown/RTF export do not require a model API. Only summarization, translation, title generation and AI Q&A need a working model. Without a key you can still record and export the transcript.

### Custom providers

**Settings → Model Providers** lets you add and switch between multiple endpoints:

- Display name, Base URL (either base or full `/chat/completions`), model name;
- Auth style: `Authorization: Bearer`, `api-key` header, or none (local models);
- Streaming (SSE) support and image/vision input support;
- *Test connection* sends "Reply with OK only" using the current draft and reports latency or a concrete error;
- API keys live in Keychain (iOS), Keystore/EncryptedSharedPreferences (Android), or DPAPI (Windows). Only redacted metadata is stored in settings files.

---

## 5. Cloud Space and iCloud Mirror

- **Default (local mode)**: everything is stored per meeting under `Application Support/EchoMinutes/Meetings/<UUID>/`. The Cloud Space tab aggregates, searches, filters and plays back recordings fully offline.
- **Optional iCloud Drive mirror**: when an iCloud container is present, `CloudMirrorService` mirrors `meeting.json`, `minutes.md`, `transcript.md` and attachments on save, uploads `audio.m4a` after recording ends (avoiding repeated copies during recording), and pulls down cloud-only or newer meetings on launch.

  To enable (requires a developer account):
  1. In Xcode: target `EchoMinutes` → *Signing & Capabilities* → add **iCloud** with **Cloud Documents** and container `iCloud.com.echominutes.app`;
  2. Configure entitlements as in `Config/EchoMinutes.iCloud.entitlements` (do not reference entitlements whose capabilities you have not enabled, or signing fails);
  3. Optionally add `NSUbiquitousContainers` to `Config/Info.plist` so the folder shows up in the Files app.

- **Cross-platform sync (Android / Windows / iOS)**: all clients include a pluggable sync framework against the `meeting.json` v1 contract (with `updatedAt` and LWW merge); the sync backend itself is deferred. See [`docs/SYNC_API.md`](docs/SYNC_API.md).

---

## 6. Data Storage

```text
Application Support/EchoMinutes/Meetings/<UUID>/
├── meeting.json      # Full meeting: transcript, translations, summary, notes, titles, template, attachments, updatedAt
├── minutes.md        # Minutes (incl. notes and attachment excerpts), rewritten on every save
├── transcript.md     # Timestamped transcript with translations, rewritten on every save
├── audio.m4a         # AAC 128kbps recording (deleted on completion in incognito mode)
└── Attachments/      # Original attachment copies (PDF / images / text, etc.)
```

- Saved on every committed utterance, debounced note edits, attachment changes, summary updates and recording end.
- Meeting list, Cloud Space, detail page and exports all read the same local data.
- Incognito mode deletes only the audio file; everything else is kept.

---

## 7. Repository Layout

```text
EchoMinutes/            iOS / iPadOS native app (SwiftUI, AVFoundation, Speech, ActivityKit)
EchoMinutesShared/      RecordingActivityAttributes (shared by App and Widget)
EchoMinutesWidgets/     Dynamic Island / Lock Screen Live Activity Widget Extension
EchoMinutesTests/       Unit tests (bilingual selection, endpoints, Markdown/mind map, diarization, acoustic features, PDF/RTF/Markdown)
android/                Android native app (Kotlin 2.0, Compose, Material 3, OkHttp)
desktop-windows/        Windows native desktop app (C# / .NET 8 WPF, single-file exe)
desktop/                Desktop Web console (MDUI 2 offline assets + IndexedDB)
Config/                 Info.plist, Widget plist, Secrets.xcconfig, Secrets.example.xcconfig, optional iCloud entitlements
scripts/gen_xcodeproj.py  Xcode project generator
scripts/build_ipa.sh      Build unsigned IPA on macOS, or export a signed IPA
.github/workflows/        GitHub Actions: unsigned iOS IPA, Android debug APK, Windows native exe
docs/                   INSTALL_WITHOUT_MAC.md, SYNC_API.md, DESIGN.md
CHANGELOG.md            Changelog (Keep a Changelog)
CONTRIBUTING.md         Contributing guide
SECURITY.md             Security policy and key-handling notes
LICENSE                 MIT License
```

### Recording & real-time pipeline (iOS)

1. `RecordingViewModel.start()` requests microphone and speech-recognition permissions;
2. `MeetingRecorder` processes audio on a serial queue: writes AAC, feeds two `SFSpeechAudioBufferRecognitionRequest` instances (zh / en), computes RMS level and VAD, extracts acoustic features every ~0.4 s and clusters speakers;
3. Recognition callbacks return to the same serial queue; `BilingualSelector` picks the displayed text and `.live` events update the UI on the main thread;
4. After ~1.5 s of silence or 50 s task limits, an utterance is committed (start/end time, speaker, language) and a fresh recognition task starts;
5. `RecordingViewModel` persists the meeting, triggers per-sentence and throttled live translation, refreshes the summary with the active template, and updates the Live Activity;
6. On stop, it writes the final minutes, auto-generates titles (never overwriting custom titles) and mirrors audio to iCloud if available.

---

## 8. Known Limitations

- **Real-device end-to-end testing pending**: CI verifies build and packaging. Recording, speech recognition, diarization quality, Dynamic Island behavior and free-signing flows must still be verified on physical devices.
- **Speaker diarization**: lightweight on-device acoustic clustering, not a cloud speaker-verification model. Works best with 2–4 speakers with distinct pitch/timbre; similar voices may merge or switch, and you can rename speakers manually. A new speaker needs ~0.8 s of speech to form a stable cluster.
- **Transcription languages**: live recognition covers Chinese and English; other languages can still be handled via translation/summary prompts.
- **Accuracy**: depends on Apple's speech recognition. On-device recognition is preferred with automatic fallback to online recognition. Heavy noise, overlapping speech and jargon reduce accuracy. Segments are committed after ~1.5 s pauses with ~0.5–1.5 s display latency.
- **Summary/translation latency & cost**: depends on the chosen model's rate limits and network. By default summaries refresh every ~20 s, every 3 utterances or on note/attachment changes. After failures such as HTTP 401, automatic retry is paused for 15 s to avoid request storms.
- **Templates**: 8 built-in templates for common scenarios; extend in `SummaryTemplate.swift` (iOS) or the corresponding template files on other platforms.
- **Word export**: RTF format (opens in Word / Pages), not `.docx`.
- **Dynamic Island**: shown on iPhone 14 Pro / Pro Max and later; other devices get the Lock Screen Live Activity. Simulators usually do not show the Dynamic Island. If Live Activities are disabled for the app, it degrades gracefully.
- **Liquid Glass**: iOS 26's native Liquid Glass is unavailable on iOS 17, so EchoMinutes ships custom glass materials and motion compatible with iOS 17.6. Android uses `Modifier.liquidGlass()` over an aurora backdrop; Windows uses Mica/Acrylic with glass cards; the Web console uses `backdrop-filter`.
- **MDUI**: MDUI is a Web Components framework and cannot run inside native SwiftUI or Compose. It powers the desktop Web console (`desktop/`), styled to match the clean Apple-like look described in `docs/DESIGN.md`.
- **Account sync**: pluggable client framework and `meeting.json` v1 contract are built in; the sync server is deferred. See `docs/SYNC_API.md`.
- **Privacy**: when summary, translation, titling or Q&A are enabled, utterance text, notes and attachment excerpts are sent to your configured model provider. Please follow your organization's data-compliance rules.

---

## 9. Platforms & Roadmap

### Projects

| Platform | Directory | Tech stack | Run / build |
| --- | --- | --- | --- |
| iOS / iPadOS | `EchoMinutes/` | SwiftUI + AVFoundation + Speech + ActivityKit | Xcode or GitHub Actions `build-unsigned-ipa.yml` |
| Android | `android/` | Kotlin 2.0 + Jetpack Compose + Material 3 + OkHttp | Android Studio or GitHub Actions `build-android-apk.yml` |
| Windows desktop | `desktop-windows/` | C# / .NET 8 WPF (native single-file exe) | Visual Studio or GitHub Actions `build-windows-exe.yml` |
| Desktop Web console | `desktop/` | MDUI 2 (bundled offline) + IndexedDB | Open `desktop/index.html` or serve statically |

All platforms share the `meeting.json` v1 contract, 8 summary templates, PromptBuilder semantics and the pluggable sync framework. The visual language is a clean, translucent Apple-like style with Liquid Glass (see `docs/DESIGN.md`).

### Roadmap

1. On-device regression on macOS/Xcode, UI tests and long-recording stability tests;
2. Cross-platform account service (`docs/SYNC_API.md`): login, incremental sync, object storage for audio/attachments, conflict merging;
3. More summary templates, `.docx` export, optional server-side ASR and speaker diarization models;
4. Live Activity quick actions (pause / mark), Apple Watch and home-screen widgets.

---

## 10. Open Source & Contributing

### About

**Harward** — author and maintainer of EchoMinutes. Likes clean, translucent interfaces and thoughtful interaction details. This app is independently designed and open-sourced by an individual under the MIT license. You're welcome to discuss, suggest and contribute on GitHub.

- Repository: <https://github.com/Harward-Hau/EchoMinutes>
- Author's GitHub: <https://github.com/Harward-Hau>

- **License**: MIT — free to use, modify and distribute (keep the copyright and license notice).
- **Changelog**: see [CHANGELOG.md](CHANGELOG.md), following Semantic Versioning.
- **Contributing**: Issues and Pull Requests are welcome. Dev environment, code style, template extension and pre-submit checks are in [CONTRIBUTING.md](CONTRIBUTING.md).
- **Security**: do not disclose vulnerabilities, tokens or user data in public issues; report privately as described in [SECURITY.md](SECURITY.md).
- **Issue templates**: bug report and feature request templates plus a private security report link are configured.
- **Secret safety**: no real API keys are in this repo. `Config/Secrets.xcconfig` is git-ignored — do not commit it. If you accidentally leak a token or API key, revoke and regenerate it immediately.

### Acknowledgements & Disclaimer

- PDF layouts were inspired by sample exports provided by the requester. This project is an independent implementation and contains no third-party code or assets from other apps.
- This project is not affiliated with or endorsed by iFLYTEK Spark, OpenAI or Apple. Using third-party model APIs is subject to their terms and your own billing.
- When recording, transcribing, translating or summarizing, comply with local laws, other people's privacy rights and your organization's data policies.
