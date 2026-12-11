<p align="center">
  <img src="docs/icon.png" width="160" alt="Peek icon">
</p>

<h1 align="center">Peek</h1>

A macOS menu bar app: drag with three fingers on the trackpad to temporarily move the active window aside; lift your fingers and the window glides back to where it was. Handy to glance at what's behind it.

English (default) and Russian, switchable from the menu.

## Install

Requires macOS 13+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
make signing   # once: creates a local code signing cert, so permissions survive updates
make install   # builds, copies to /Applications and launches
```

On first launch grant **Accessibility** access (System Settings → Privacy & Security → Accessibility).

## Trackpad conflicts

macOS uses three-finger swipes for Mission Control / switching spaces. Turn those off or move them to four fingers in System Settings → Trackpad → More Gestures, or switch Peek to four fingers in its menu.

## Menu

- Enabled, Fingers (3/4), Speed, Language (English/Русский)
- Launch at Login
- Check for Updates / Install Update

## Updates

The build records the git commit, branch and `origin` remote it was built from. Peek checks the remote branch every 3 hours (and on demand). When a new commit is pushed, it clones the branch into `~/Library/Application Support/Peek/source`, rebuilds, swaps the installed app and relaunches. Log: `~/Library/Logs/Peek/update.log`.

Without `make signing` the app is signed ad-hoc and macOS asks for Accessibility access again after every update.
