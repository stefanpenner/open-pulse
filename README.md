# Open Pulse

<p align="center">
  <img src="icon.png" width="128" height="128" alt="Open Pulse app icon">
</p>

An independent iOS app that controls a compatible neck-worn Bluetooth device. Version 1.1. Requires iOS 26 or later.

<p align="center">
  <img src="screenshot-home.png" width="280" alt="Open Pulse home screen with radial dial and intensity meter">
</p>

## Why

The official app requires an account and an internet connection. Open Pulse talks directly to your device over Bluetooth.

Open Pulse needs no account, no subscription, and no network access. All data stays on your iPhone. See [PRIVACY.md](PRIVACY.md).

## What

- **Precision Dial:** A 60-tick radial dial on an OLED-black screen.
- **Intensity Meter:** Nine hardware levels with tap, scrub, and step controls.
- **Modes:** Five preset patterns plus manual Custom control.
- **Tapper:** Optional left-right tick-tock audio, phone haptics, or paired controller haptics.
- **iOS Integration:** Live Activity, Dynamic Island, Shortcuts, and optional write-only Apple Health Mindful Minutes.

| Mode | Default | Pattern |
|------|---------|---------|
| Stress | 6 min | Both sides, steady intensity |
| Breathe | 5 min | Guided breathing, active on hold and exhale |
| Sleep | 10 min | Use before sleep, rotating channels with fade-out |
| Focus | 6 min | Left side, 30 s on and 30 s off |
| Ease | 8 min | Gentle intensity wave, or burst |
| Custom | 10 min | Manual channel, timer, and intensity |

Parameter notes and sources are in [research.md](research.md).

## How

1. Open `OpenPulse.xcodeproj` in Xcode.
2. Select your iPhone.
3. Press Run.

Run fast pure-logic tests on macOS:

```bash
swift test
```

Run the full simulator test suite:

```bash
xcodebuild test -project OpenPulse.xcodeproj -scheme OpenPulse \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -quiet
```

## Legal

Open Pulse is for general wellness device control only. It is not a medical device. It does not diagnose, treat, cure, or prevent any disease. Follow your hardware maker's safety instructions.

Open Pulse is an independent, unofficial open-source project. It is not made by, endorsed by, or affiliated with Pulsetto or Nintendo. Pulsetto, Joy-Con, and Apple Health are trademarks of their respective owners.

Inspired by [PulseLibre](https://github.com/jooray/PulseLibre), [hydrasparx/pulsetto](https://github.com/hydrasparx/pulsetto), and [pulse-libre](https://github.com/parallaxintelligencepartnership/pulse-libre).
Licensed under the [MIT License](LICENSE).
