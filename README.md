# Thinkly

Android app for offline chat, document questions, practice papers, reminders and saved actions. The launcher shows Thinkly. The public release version is 1.0.0 with Android version code 25.

## Google Play

Use [the Play release guide](play/README.md) for signing and product setup. The intended Singapore price is S$29.99 for one permanent purchase. Price and availability come from Google Play. The app does not grant a free Pro entitlement.

The branch workflow checks the release build without signing it. Do not upload the unsigned artifact as a production release. Configure Google Play, build with the registered upload key, and verify billing before rollout.

## Development

Use Flutter 3.38.5, Java 17 and the Android SDK with NDK and CMake. Run the following commands from the project root.

```sh
bash scripts/setup_llama.sh
bash scripts/voice.sh
flutter pub get
flutter test
```

Keep keystores, passwords and service account credentials outside the repository.
