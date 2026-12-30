# How to verify Inkbar

Use Xcode 27 with the macOS 27 SDK. Run commands from the repository root.

## Build and test

```sh
make lint
make check
make smoke
```

- **Lint** checks formatting with the Swift toolchain shipped in Xcode.
- **Check** runs the unit tests and builds an optimized universal app. The tests cover the status button, closing and reopening the panel, control layout, corner geometry, display selection, preference reset and simulated login responses.
- **Smoke** runs a short-lived test app in a separate sandbox. You will briefly see a second drop, its panel and the optional corners. It exercises the app delegate and controls directly and checks that all test windows disappear. It never changes the real app’s settings or registers a login item.

Run `make verify` to repeat the checks on the release. [The verification script](../Tools/verify.sh) checks both architectures, code signatures, the hardened runtime, sandbox entitlements, the privacy manifest, embedded resources and linked libraries. It also checks for common sensitive imports and local build paths. These regression checks cover specific risks. They do not constitute a full security audit.

## Inspect the implementation

- [Backdrop.swift](../Sources/Backdrop.swift) reads the area reserved by macOS, places a passive black window underneath the system menu and reuses it across layout changes. The optional corner windows sit below normal application windows. The bottom pair uses the lower display edge and stays clear of the Dock. A single delayed check accounts for display changes that settle after the initial notification.
- [Artwork.swift](../Sources/Artwork.swift) draws the status item and corner geometry. The sample landscape is local artwork. Corner radii are 10, 16 and 24 points.
- [AppDelegate.swift](../Sources/AppDelegate.swift) handles menu activation, shortcut clicks, hiding and restoring the icon. It reads the app’s own launch event if the icon was hidden.
- [Panel.swift](../Sources/Panel.swift) checks whether the icon has a usable position in the menu bar. During restoration Inkbar briefly observes its own window layout. If no position becomes available within 300 ms, the panel opens at the top center. Showing or cancelling the panel removes the temporary observers.
- [Settings.swift](../Sources/Settings.swift) stores local choices and delegates login registration to macOS. The display preference stores a group without identifying a monitor.

## Measure idle use

Open one copy of the release and close the options panel. From Terminal, run the following for a one-minute sample.

```sh
mkdir -p .build
xcrun clang -O2 -Wall -Wextra -Werror Tools/MeasureIdle.c -o .build/measure-idle
.build/measure-idle "$(pgrep -x Inkbar)" 60
```

[MeasureIdle.c](../Tools/MeasureIdle.c) is a developer tool excluded from the app. It checks the process name and start time, reads macOS resource counters and converts Mach ticks with the local timebase. Physical footprint and resident memory are different measures. Process counters exclude WindowServer and other system work. The kernel’s energy estimate is not a battery-life measurement.

## Additional checks

To check hidden-icon recovery, turn off **Show Inkbar icon** and reopen the same copy from Finder or Spotlight. The panel should appear directly below the restored icon without flashing at the bottom of the screen. Click the drop again and confirm that the panel stays closed.

`make preview` renders light and dark controls offscreen in `.build/controls`. It only draws Inkbar’s own views with test data. `make artwork` rebuilds the illustration and all icon sizes with Core Graphics, iconutil and pngcrush. PNG compression is checked against the decoded pixels. The shipped app does none of this build work.

The Xcode project is checked in. XcodeGen is only needed to regenerate it after editing `project.yml`.

Before distributing a build, check physical clicks, keyboard navigation, hot-plug, display arrangements, Spaces, an actual login and sleep/wake on the target hardware. Automated tests use simulated displays and launch events for scenarios the test Mac may not support.
