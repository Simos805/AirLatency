<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/icon-Dark.png">
    <img src="docs/icon-Default.png" width="128" alt="AirLatency icon">
  </picture>
</p>

# AirLatency

A small macOS app that switches AirPods to their low latency Bluetooth mode whenever you want it, not only in full-screen games. Handy for video editing in Final Cut Pro.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.png">
    <img src="docs/window-light.png" width="444" alt="The AirLatency window">
  </picture>
</p>

## What it does

- **Low latency:** turns on macOS Game Mode by hand, and with it the low latency mode of AirPods. On the AirPods it was developed with, macOS reported a drop from 150 ms to 60 ms.
- **Automatic low latency:** turns it on only while one of the apps you choose is open *and* sound is going to AirPods.
- **Keep AirPods awake:** under the same condition, plays an inaudible signal so the audio connection stays active.
- **Live latency:** shows the value macOS logs for the headphones each time it changes.
- **Runs in the background:** closing the window or pressing ⌘Q hides the app completely. Open it again to get the window back, or use the Quit button to stop it.

The interface is translated into 36 languages. The translations have not been reviewed by native speakers, so corrections are welcome in [`Localizations.txt`](Localizations.txt).

## Requirements

- An Apple silicon Mac with macOS 15 or later. It has only been tested on macOS 27.3.
- Xcode 26 or later, **also for running the app**: Game Mode is controlled with Xcode's `gamepolicyctl` tool.
- An administrator account for the latency reading, which comes from the system log.

## Build

```bash
zsh build.sh
```

This creates `AirLatency.app` in the same folder. Move it to Applications before you turn on "Open at login".

## Good to know

- The number is the latency macOS sets for the Bluetooth link, not an acoustic measurement.
- macOS keeps reporting about 160 ms to other apps in both modes. An editor that delays the picture to match may therefore show it slightly after the sound, so check lip sync with the mode off.
- Game Mode gives games priority and may slow down background work. Turn it off for long exports.
- Beats headphones are detected too, but have not been tested.
- The latency reading depends on undocumented log messages and may stop working after a macOS update.

## How it works

| File | Role |
|---|---|
| `GameMode.swift` | Runs `gamepolicyctl game-mode set on` or `auto` |
| `BluetoothLatency.swift` | Reads the latency from the system log, only while the window is open |
| `KeepAlive.swift` | Plays a signal at about -100 dBFS without blocking sleep |
| `Model.swift` | Decides when each feature runs |

Not affiliated with Apple. AirPods, Final Cut Pro and macOS are trademarks of Apple Inc.
