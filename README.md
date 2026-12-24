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
- **Automatic low latency:** turns it on only while one of the apps you choose is open *and* sound is going to AirPods or Beats.
- **Keep audio awake:** plays an inaudible signal so the start of a sound is not cut off. It runs while one of the same apps is open *and* sound is going to a device you choose, such as AirPods or a Studio Display. Until you choose others, that is AirPods and Beats.
- **Live latency:** shows the value macOS logs for the headphones each time it changes.
- **Updates itself:** finds new versions and installs them when you are not using it. Nothing else needs to be installed. See the [changelog](CHANGELOG.md).
- **Runs in the background:** closing the window or pressing ⌘Q hides the app completely. Open it again to get the window back, or use the Quit button to stop it.

The interface is translated into 36 languages. The translations have not been reviewed by native speakers, so corrections are welcome in [`Localizations.txt`](Localizations.txt).

## Requirements

- An Apple silicon Mac with macOS 15 or later. It has only been tested on macOS 27.3.
- An administrator account for the latency reading, which comes from the system log.

## With or without Xcode

You do not need Xcode, but the app behaves a little differently if you have it. It checks by itself and picks the method; there is nothing to choose.

| | With Xcode | Without Xcode |
|---|---|---|
| **What you see** | Nothing. Low latency turns on silently. | macOS visibly turns on Game Mode each time low latency starts, for example when you open Final Cut Pro with automatic mode on. |
| **Setup** | None | Once, with an administrator password |
| **How it works** | Xcode's own `gamepolicyctl` tool | An invisible helper app that macOS treats as a game |

**Why the difference?** AirPods switch to low latency only while Game Mode is on, so both methods turn it on. Only Apple's own tool can do that silently. Apple ships it inside Xcode and its license does not allow including it in this app. Without it, the app has to look like a game to macOS, so macOS announces Game Mode as it would for any game.

In testing, both methods brought the same AirPods down to 60 ms. If the Game Mode notice bothers you, installing Xcode is enough: the app uses it the next time it starts.

## Install

1. Download `AirLatency.dmg` from the [latest release](https://github.com/Simos805/AirLatency/releases/latest), open it and drag AirLatency to Applications.
2. Open AirLatency. It is not notarized by Apple, so macOS blocks it the first time. If you trust it, go to System Settings > Privacy & Security and choose Open Anyway.
3. If the app shows **Set Up…**, click it and enter an administrator password. It only appears when Xcode's tool is not available.

### Updates

AirLatency looks for a new version every day and installs it by itself. It waits until its window is closed and neither low latency nor Keep audio awake is running, so it does not interrupt your work. It then restarts in the background, without opening a window.

In the window you can change the check to every week or never, turn off **Install updates automatically**, or click **Check Now**. When a new version is waiting, that button turns into **Update Available…**; click it to install right away.

The check only downloads a small file from this repository. Updates are installed only if they are signed with the developer's key.

The first copies of version 1.0 could not update themselves. If yours has no Check for Updates… in the AirLatency menu, download the app once more.

### What the setup changes

This applies only without Xcode. macOS normally allows Game Mode only for a full-screen game in front. The setup turns off those two requirements in `/Library/Preferences/com.apple.gamepolicyd`: `fullscreenRequirementEnabled` and `inputFocusRequirementEnabled`.

These settings are undocumented and apply to the whole Mac. Other games may also turn on Game Mode while in a window or in the background, and a macOS update may stop the settings from working.

**If you ran the setup**, before you delete the app choose AirLatency > Undo Setup… in the menu bar. Deleting the app alone does not restore the settings.

## Build

Building needs Xcode 26 or later. The first build downloads [Sparkle](https://sparkle-project.org), the open source framework used for updates, and verifies its checksum.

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
| `GameMode.swift` | Picks the method, runs Xcode's tool or the setup and helper, and reads the Game Mode state |
| `Helper/` | An invisible app declared as a game. Used only without Xcode; Game Mode stays on while it runs |
| `BluetoothLatency.swift` | Reads the latency from the system log, only while the window is open |
| `KeepAlive.swift` | Plays a signal at about -100 dBFS without blocking sleep |
| `Updates.swift` | Finds and installs new versions with Sparkle |
| `Model.swift` | Decides when each feature runs |

Not affiliated with Apple. AirPods, Final Cut Pro and macOS are trademarks of Apple Inc.
