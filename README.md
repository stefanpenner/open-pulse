# Open Pulse

<p align="center">
  <img src="icon.svg" width="128" height="128" alt="Open Pulse app icon">
</p>

An open-source iOS app for the [Pulsetto](https://pulsetto.tech) neck-worn device over Bluetooth. Version 1.1. Requires iOS 26 or later.

<p align="center">
  <img src="screenshot-home.png" width="280" alt="Open Pulse Precision Dial home screen with 60-tick radial dial and 9-bar intensity meter">
</p>

## Why

The official app requires an account and an online login. When you are offline, or when its login service is down, you may not be able to use the device.

Open Pulse is a private, local-only alternative. It talks directly to the device over Bluetooth LE with no account, no subscription, no network access, and no tracking.

Open Pulse is not made by or affiliated with Pulsetto. Pulsetto is a trademark of its owner.

## Highlights

- **Precision Dial UI (iOS 26 Liquid Glass):** OLED-black canvas built for dark rooms, a 60-tick radial session dial, compact hardware status bar, and circular Liquid Glass utility controls.
- **Tactile 9-bar hardware intensity meter:** Maps 1:1 to Pulsetto's 9 discrete levels with tap-or-scrub control, `−`/`+` steppers, and live *active vs. target* feedback during soft-start ramps, Ease waves, and Sleep fade-outs.
- **Guided sessions + Custom control:** Five evidence-informed modes plus full manual channel control, all starting with a gentle soft-start ramp.
- **Bilateral tapper:** Optional on-device left/right tick-tock audio, iPhone haptic taps, and paired Joy-Con haptics synced to one beat.
- **Live Activity, Dynamic Island & Shortcuts:** Lock Screen / Dynamic Island countdown with pause/resume/stop and intensity nudges, plus Control Center & Siri App Intents.
- **Hardware safety & telemetry:** Durable off-command confirmation across reconnects and background wakes, official 3.5–3.9 V battery curve, charging state, signal quality, and firmware info.
- **Opt-in Apple Health & local alerts:** Optionally writes completed Breathe sessions as Mindful Minutes (write-only; never reads Health) and schedules local session-end alerts or quiet daily reminders.

## Modes

| Mode | Default | Behavior |
|------|---------|----------|
| **Stress** | 6 min | Both sides, steady intensity with soft-start |
| **Breathe** | 5 min | Breathing orb inside the dial (Calm or Meditate pace), gated on hold and exhale |
| **Sleep** | 10 min | Use before sleep — rotating channels with gradual fade-out |
| **Focus** | 6 min | Left side, 30 s on and 30 s off |
| **Ease** | 8 min | Gentle ±1 intensity wave, or burst duty cycle |
| **Custom** | 10 min | Manual channel (`OFF`, `Left`, `Ramp`, `Right`, `Both`), timer, and intensity |

This app is for general wellness device control only — not a medical treatment. Parameter notes and citations are in [research.md](research.md).

## Build & Test

Open `OpenPulse.xcodeproj` in Xcode, choose a device, and press Run (**⌘R**).

Build from the command line:

```bash
xcodebuild -project OpenPulse.xcodeproj -scheme OpenPulse \
  -destination 'generic/platform=iOS' build
```

Run fast pure-logic tests on macOS (SwiftPM, `Package.swift`):

```bash
swift test
```

Run the full iOS Simulator test suite:

```bash
D='platform=iOS Simulator,name=iPhone 18 Pro'
xcodebuild test -project OpenPulse.xcodeproj -scheme OpenPulse \
  -destination "$D" -derivedDataPath build/sim -quiet
```

View model tests construct isolated instances via `testVM(...)` with fake BLE, ActivityKit, HealthKit, notification, reminder, and audio doubles.

## Credits

Inspired by [PulseLibre](https://github.com/jooray/PulseLibre) by Juraj Bednar, [hydrasparx/pulsetto](https://github.com/hydrasparx/pulsetto), and [pulse-libre](https://github.com/parallaxintelligencepartnership/pulse-libre). Their reverse engineering of the device protocol made this app possible.

License: [GLWTS](LICENSE).
