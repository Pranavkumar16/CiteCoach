# Thinkly 1.7.0 (Build 14)

Open the source directory in Android Studio or VS Code. The adjacent cut directory holds the editable animated welcome. The video is already bundled in assets/video/welcome.mp4.

## Build for Android

Use Flutter 3.38.5, JDK 17, Android SDK with platform and build tools, CMake and the NDK selected by Flutter. Target a physical ARM64 Android device running API 24 or newer. From this directory run

```sh
bash scripts/voice.sh
flutter pub get
flutter test
flutter build apk --debug --target-platform android-arm64
flutter run
```

The APK output is build/app/outputs/flutter-apk/app-debug.apk. Android uses com.thinkly.offline.reminders so Thinkly installs separately from CiteCoach. Dart imports and native bindings retain their original namespace. The bundled inference sources are from llama.cpp b7548. If a later Git checkout omits this ignored directory, run bash scripts/setup_llama.sh before building. Use source as the repository root for GitHub Actions. The iOS project is inherited and the Android native integration is the supported target for this handoff.

## Walkthrough

1. On first launch, play or skip the 43-second introduction. Sound starts muted. Complete the one-time in-app download with at least 2 GB free. The app checks the file size and SHA-256. Scanning and arithmetic practice can also run without AI setup.
2. Try Chat for everyday questions. Scan a page, select a PDF or paste text. Review OCR before saving to Library. Open a saved file for questions with references.
3. In Chat open Thinkly Spaces. Choose Work, Education or Personal. Tap the folder to assign a Library document. Selecting a file that already belongs to another Space moves it. All originals remain accessible from Library.
4. Under Agents, create a named instruction profile or choose a preset. Ask a question. Under Flows, save a repeatable task or run a brief, quiz or action search. These are user-triggered tasks. They use up to four keyword-ranked page excerpts in the selected Space. The action search uses local keyword matching. Review the pages before relying on an answer.
5. Under Learn make a Primary 1–3 arithmetic test with 5, 10, 20 or 30 questions. Choose a topic or mixed practice. Share the student paper and key separately. The samples folder in this archive shows both formats. The generator does not replicate an uploaded exam format.

## Design and video

The Flutter interface uses a blue-to-teal gradient, frosted controls and opaque reading surfaces. High contrast or reduced motion suppresses the glass blur. See lib/core/widgets/liquid_glass.dart. The icon source is assets/icons/thinkly.svg. To regenerate the icons install @resvg/resvg-js and run node scripts/render-icon.cjs.

To edit the introduction use cut/film/index.html. In cut run npm ci, bash render.sh and bash finish.sh on Linux with Node 24, Python, NumPy, SciPy and FFmpeg. The last step replaces the bundled video. Retain both sibling directories.

## Validation and release limits

The Dart frontend, native ARM64 inference library and Kotlin bridge compiled separately. Headless checks covered setup with the introduction already marked seen, navigation, local Space filtering and moving files, saved tool records, test generation and the presence of both export controls. The arithmetic harness checked 13,500 answers and PDF contents. The two tool scripts are development harnesses for a Flutter engine with SQLite FFI.

Before distributing, resolve packages, run the complete Flutter test suite and verify on a physical phone. Test first launch, pause and resume, offline inference in airplane mode, camera permissions, scanned PDF OCR, sharing and deletion. Check data retention, speech services and file destinations before using sensitive material. Spaces filter retrieval within one app and share one local database. They provide no separate authentication or per-Space encryption. Review third-party licenses and configure your own signing key before store distribution. The inherited release build uses debug signing.


## Voice and meetings

Run bash scripts/voice.sh before local Android builds. It checks the English speech package SHA-256 and prepares bundled assets. Speech transcription uses Vosk on device. Read aloud selects an installed English voice marked as offline by Android. In Chat, open Listen to meeting after everyone agrees. Keep the app visible. Review the transcript before using the agent or saving it. The agent processes the first 2,400 characters. Find tasks checks the whole transcript with keyword matching. No background recording or payments are enabled. Settings includes Watch introduction.

For voice commands in Spaces, tap the microphone and say Run followed by the saved Flow name, review and tap Use this text. A matching command runs the saved prompt in the selected Space. Review all results and names before sharing.


## Reminders
Use the bell in Chat to test, add or cancel reminders. Typed and spoken English requests such as “Remind me tomorrow at 9 AM to submit my report” open a confirmation screen. Choose a time and check the phone’s local date. Meetings and agent output can suggest tasks for review. Nothing runs until you confirm. Only the approved reminder is scheduled, not the agent itself. The 15-second test and reminders use Android inexact alarms. Delivery can be delayed, especially when idle. Notifications require permission. Titles are stored locally and may appear in notifications. Reopen the app after a force stop. Rebooted devices restore pending alarms after unlock. This development build installs separately from 1.2.

### Thinkly 1.4 test build
This branch produces a side-by-side ARM64 preview. Open Chat → Thinkly Today and paste “Alex will submit the report in two minutes.” Allow notifications. Check the next alert, complete the task, then refresh. Tasks are extracted from English action patterns on this device. Dates without times default to 9 AM local, next week defaults to Monday. Android alarms are inexact. The 8 AM summary covers active tasks. Tasks survive source deletion. Delete them separately in Today.

Use Settings → Thinkly Pro to test both tiers without money. Local quotas reset with the device calendar and can reset on clearing data. The preview is not for sale. Before a Play release, use stable release signing, remove PRO_PREVIEW, set PLAY_PUBLIC_KEY to the Play app licensing public key, configure thinkly_pro_lifetime as a non-consumable and verify the purchase, restore and refund lifecycle with Play testers. Purchase signatures are checked locally. Add server-side revocation reconciliation before accepting payments.

### Thinkly 1.4.1 beta
Share a single image, PDF (up to 25 MB) or plain text into Thinkly. Review before saving or tracking. First-time setup must finish before review. Use Settings → Privacy and alerts for the optional app lock and a notification test. App lock uses local authentication, not file encryption. Check on physical devices before relying on it.

In Spaces, choose New agent and select a template. Use Pro preview for multiple agents. Returning to Free keeps one chosen agent and flow active in Work. Others stay paused. Previously tracked actions continue until completed. No paid subscription is active in the preview. The seven-day recap covers tasks still stored on this phone. The activity log keeps up to 80 recent events.

For future beta updates, use package com.thinkly.offline.focus162 and a higher versionCode. The CI artifact uses a temporary debug certificate. Run scripts/sign-beta.sh on a trusted signing machine before distributing. Preserve the same private keystore outside the repository and verify the certificate fingerprint for each update.
