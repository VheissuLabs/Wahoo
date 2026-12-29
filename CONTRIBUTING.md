# Contributing to Wahoo

Wahoo tiles ordinary windows on the macOS desktops people already use. Keep System Integrity Protection enabled. A change should leave unrelated windows, desktop order, pointer position and keyboard shortcuts alone.

## Report a problem

Check [troubleshooting](docs/troubleshooting.md), then [open a report](https://github.com/VheissuLabs/Wahoo/issues/new/choose). A numbered sketch is especially useful. For example, “Desktop 3 had A on the left and B on the right. I moved A to Desktop 4. B stayed half width after I swiped back.”

Reports are public. Replace titles with A and B. Crop screenshots, hide personal paths and review any diagnostic output first. You can include the [support summary](docs/troubleshooting.md#inspect-the-running-setup) if available. Please leave out full logs, private documents, credentials and exact-title rules. [What Wahoo reads and saves](docs/trust.md)

A short [compatibility report](docs/compatibility.md) helps even when everything works. Reports from physical Intel Macs, multiple displays and older supported macOS releases are particularly useful.

## Try a change

Build on macOS with Xcode and the command-line tools. No signing certificate is needed for the local tests. The production build and your dotfiles can stay in place.

```sh
make
make test test-actions
xcrun swift-format lint --strict *.swift Tests/*.swift Tools/*.swift
```

The first command builds a local app. `make test` checks the layout engine, shortcuts, configuration, menus, Settings and documentation. `make test-actions` runs the bundled scripts against a test receiver. It works without Raycast.

To run a separate test configuration, quit the running manager first. Choose a separate bundle identifier in an ignored `.local-bundle-id` file **before building** if you need separate local app settings. Rebuilding an ad hoc copy may require fresh Accessibility approval.

```sh
test_config="$(mktemp -d)"
XDG_CONFIG_HOME="$test_config" ./Wahoo.app/Contents/MacOS/Wahoo
```

This separates `config.json` only. The app still acts on real windows and shares the Mac’s login and permission settings. Avoid changing login registration while testing. Quit the development copy before reopening the one in Applications.

### Replay a synthetic tiling scenario

Run `make replay < Tests/Diagnostics/idle-dock.json` to check a simulated desktop against Wahoo’s Mission Control detector. Replay runs entirely in the test executable, before AppKit starts. It uses synthetic window data and never moves real windows.

For a new regression, create a fictional fixture in `Tests/Diagnostics` and add its expected outcome to `DiagnosticReplay.check()`. Both `make test-controls` and `make test` run the scenarios.

### Optional live checks

Run `make test-outline` on an ordinary desktop to check the focus ring with and without an attached panel. It uses one disposable window.

The Settings probe and live tiler checks need Accessibility permission for the test host. Leave the Mac unlocked and the mouse button released. The tests use their own windows. Avoid changing Spaces during the run.

`make test-primary` needs one visible ordinary desktop with at least 910 × 580 points of usable space on any display. It compares four disposable windows with the expected frames in Tall, Wide and Centered. `make test-live` and `make test-tiler` need two ordinary desktops on the main display, with one active.

`make test-memory` uses simulated screens and temporary storage. `make test-memory-live` needs two ordinary desktops on the main display. It relaunches disposable apps, checks tile and floating geometry, and returns one window to another Space without switching your view. It leaves the real workspace file alone.

With a second display showing an ordinary desktop, the live tiler also moves a disposable window across displays and back, checks both layouts and verifies the active Spaces did not change. On side-by-side displays, the memory check stages a partial drop using Accessibility and verifies the new saved home. With one display it skips these checks.

**Optional foreground check.** `make test-memory-follow-live` briefly activates a disposable app, follows it to another desktop, checks keyboard focus and switches back. Run it separately when you can leave the keyboard and mouse idle. Enable Mission Control’s Control–number shortcuts for the source and destination first. It uses temporary storage.

```sh
make test-settings-live
make test-primary
make test-live
make test-tiler
make test-memory-live
```

For a geometry fix, reproduce the smallest failing case in `Tests/main.swift` or `Tests/NativeControls.swift`. Test inactive Spaces as well. For changes involving macOS behavior, include the observed result on real windows or explain which environment you still need.

## Send a pull request

- Describe the user-visible change, what you tested and what remains unverified.
- Keep settings portable and preserve existing bindings. Update the guide with the change. Run `make reference` after changing commands, IDs or defaults, then review the diff and rerun the tests.
- Describe changes to permissions, local files, networking or command handling in the [trust guide](docs/trust.md). Review all screenshots for personal information.
- Keep certificates, local IDs, compiled apps and archives out of Git. Maintainers handle [signing and packaging](docs/releasing.md) separately.

Wahoo is distributed under the [MIT License](LICENSE).
