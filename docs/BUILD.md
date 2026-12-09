# Build and run

Requirements: Godot 4.3 (stable) with Android export templates; JDK 17+; Android SDK build-tools 34 + platform 34.

```bash
godot --headless --import                       # refresh class cache
godot --path .                                  # run on desktop (keyboard or mouse-as-touch)
godot --headless --audio-driver Dummy --path . -s tests/run_tests.gd            # tests
godot --headless --audio-driver Dummy --path . -s tests/run_tests.gd -- --write-report   # writes docs/TEST_RESULTS.md
```

Android: set the SDK path in Godot's editor settings (`export/android/android_sdk_path`) and keep a debug keystore, then

```bash
mkdir -p build && godot --headless --path . --export-debug Android build/TouchBoxing.apk
adb install -r build/TouchBoxing.apk
```

`export_presets.cfg` builds without Gradle, arm64-v8a only, landscape, VIBRATE permission only, debug-signed.
Package id `studio.mundymorning.touchboxing`, version 0.1.0-poc.

Dev switches (environment variables, validation only): `TB_BOT=skilled` lets a scripted bot play for you,
`TB_SPEED=n` fast-forwards the simulation n steps per frame.
