<p align="center">
  <img src="Docs/Inkbar.png" width="92" height="92" alt="">
</p>

<h1 align="center">Inkbar</h1>

<p align="center">
  A solid black menu bar for macOS. Your wallpaper stays yours.
</p>

<p align="center">
  <strong><a href="https://github.com/jvdmce/Inkbar/releases/latest/download/Inkbar-macOS.zip">Download Inkbar for macOS (ZIP)</a></strong> ·
  <a href="https://github.com/jvdmce/Inkbar/releases/latest">Release notes and checksum</a>
  <br>
  <sub>macOS 26+ · Apple silicon and Intel · Not notarized by Apple · <a href="#install">First-open guidance</a></sub>
</p>

<p align="center">
  <a href="#build-from-source">Build from source</a> ·
  <a href="PRIVACY.md">Privacy</a> ·
  <a href="Docs/Verification.md">Testing</a> ·
  <a href="LICENSE">License</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Controls.png">
    <img src="Docs/Controls-Light.png" width="328" alt="Inkbar controls with Medium corners on all displays">
  </picture>
</p>

Inkbar draws black behind the menu titles and status icons. On a MacBook it blends the camera housing into the bar. On an external display it keeps bright wallpaper out of the menu. It works with dynamic and shuffling wallpapers because it never opens or changes them.

Built in Swift and AppKit for **macOS 26 or later**, on Apple silicon and Intel. It runs in the menu bar, stays out of the Dock and works offline.

## Install

[Download Inkbar for macOS](https://github.com/jvdmce/Inkbar/releases/latest/download/Inkbar-macOS.zip) for Apple silicon or Intel. Unzip the file, drag **Inkbar.app** to Applications and open it. Look for the **drop under a line** in the menu bar. A filled drop means on. An outlined drop means off.

> [!IMPORTANT]
> The prebuilt app is ad hoc signed and **has not been notarized by Apple**. Gatekeeper normally blocks the first launch after download. Check the [SHA-256 checksum](https://github.com/jvdmce/Inkbar/releases/latest/download/Inkbar-macOS.zip.sha256) in the [release notes](https://github.com/jvdmce/Inkbar/releases/latest) and read [Apple’s guidance](https://support.apple.com/en-us/102445) if macOS cannot verify the developer. Only consider an exception if you trust the source and have verified the download. You can also build locally.

## Build from source

Install Xcode 27 with the macOS 27 SDK. The project includes the artwork and uses Apple frameworks only. There are no packages to download. The app builds locally without a paid developer membership.

```sh
git clone https://github.com/jvdmce/Inkbar.git
cd Inkbar
make check
open -R .build/Xcode/Build/Products/Release/Inkbar.app
```

Finder will select the locally built app. Copy it to Applications and open it. This route needs no change to your Mac’s security settings.

## Controls

| Action | Result |
| --- | --- |
| Click the drop | Open the panel. Click again or press Escape to close it. |
| Option-click the drop | Toggle the bar immediately. The illustration in the panel is also a switch. |
| Corners | Choose Off, Small, Medium or Large. Medium is a good starting point for a maximized window. |
| Round bottom corners | Use the same size at the two bottom edges of the screen. Choose a corner size first. |
| Displays | Apply the effect to all menu bars, only the built-in screen or only external displays. |
| Open at Login | Ask macOS to start Inkbar at sign-in. Off by default. |
| Show Inkbar icon | Turn it off to hide the drop. Reopen Inkbar from Finder or Spotlight to restore the drop and open the controls below it. |
| Privacy | Read the local policy and reset appearance choices. Login registration is separate. |
| Quit Inkbar | Remove the bar and corners immediately. |

## How the corners work

Small black curves sit just below the menu bar at the two outer screen edges. They fill the wallpaper gaps behind rounded windows while leaving the windows themselves untouched. The optional lower curves follow the physical bottom corners of each selected screen, even if the Dock reserves space above them. The curves also show on the empty desktop. Small, Medium and Large use 10, 16 and 24 points. These are Inkbar presets and can differ from another app’s window radius. Inkbar does not track the active app or follow individual windows. It cannot fill gaps around floating windows or between tiled windows.

## Privacy and resource use

The sandboxed release has no network entitlements. It does not need Accessibility, Screen Recording, Input Monitoring, administrator access or access to personal files. No telemetry, ads, accounts or background updater. [Read the full policy](PRIVACY.md).

Inkbar responds to display, Space and wake notifications. There is no polling or continuous rendering. The panel loads on demand and is released on close. [See the checks and how to repeat them](Docs/Verification.md).

## Troubleshooting

- **The bar looks tinted.** Inkbar works best with the standard transparent menu bar. Check System Settings → Menu Bar → Show menu bar background. Reduce Transparency or Increase Contrast can also affect the result. Inkbar leaves those settings alone.
- **The titles are dark.** macOS chooses the foreground color. If a bright wallpaper makes it hard to read, Option-click the drop to switch off or choose a darker top edge for the wallpaper.
- **A screen has no black bar.** Check Displays. macOS may hide the menu during full screen or auto-hide. On a shared desktop with a single menu bar, only the primary display gets the strip.
- **The icon is hidden.** Reopen Inkbar. If the menu bar is too crowded to show the drop, the controls open near the top center of the active display.
- **Uninstall.** Turn off Open at Login if enabled, quit Inkbar and move the app to the Trash.

## Free sharing

Inkbar is **source-available** under the [Inkbar Free Sharing License](LICENSE). Use it at home, school or work. You can study, modify and share it for free. When sharing a version, provide the matching editable source under the same terms. Selling it, adding advertising or otherwise monetizing it is prohibited.
