# Try Wahoo in five minutes

[Get the latest release](https://github.com/VheissuLabs/Wahoo/releases/latest) · [See what changed](changes.md) · [Report a problem](https://github.com/VheissuLabs/Wahoo/issues/new?template=bug.md)

Wahoo automatically arranges windows on your existing macOS desktops. It runs on macOS 14 or later with System Integrity Protection enabled. You can **Pause Wahoo** from the four-tile menu at any time to release the shortcuts and stop tiling.

## Get set up

1. **Choose one install method.** Open the DMG from the [latest release](https://github.com/VheissuLabs/Wahoo/releases/latest) and drag Wahoo into Applications, or run `brew install --cask vheissulabs/tap/wahoo`.
2. **Start with an ordinary desktop.** Save your work and quit any other automatic tiler. Wahoo can rearrange existing windows on other desktops too. Open Wahoo from Applications and look for the four-tile icon in the menu bar.
3. **Review [what Wahoo can access](trust.md).** To let it move windows, enable the copy in Applications under **System Settings → Privacy & Security → Accessibility**. Wahoo picks up approval automatically.
4. **Check your keys.** New installs use Mission Control’s ⌃1–9 to switch desktops and Wahoo’s ⌃⇧1–9 to move windows. Upgrades keep the keys in your config. Review them in **Wahoo → Settings → Shortcuts**. You can do the first four checks below with the mouse.

## Try it with empty windows

Start on a clear desktop with the default Pinwheel layout. Use new, resizable windows you can close safely. A blank TextEdit document and an empty Terminal window work well.

| Try this | Look for |
| --- | --- |
| Open the two windows, then open Finder. | The first two sit side by side. Finder floats above them. |
| With the right tile focused, press ⌥H. Press ⌥→ to return, then ⌥←. | With Wahoo’s default shortcuts, both ⌥H and ⌥← focus the left tile. [View the pair in Settings](shortcuts.md#use-two-shortcuts-for-one-action). |
| In **Settings → Layout**, turn [Spacing](configuration.md#window-spacing) off and back on. | The tiles meet in the middle and fill the usable desktop. Turning Spacing back on restores your previous margins. |
| Drag one tile by its title bar into the middle of the other. | An outline marks the destination. The windows swap when you release. |
| Hold Option while dragging a tile away from its slot. Then Option-drag it to the left or right edge. | The window floats, then returns to the layout at the previewed edge. |
| Close one test window and reopen it. If that app has no other work open, try quitting and relaunching it too. | The remaining tile fills the desktop. The split returns without a click or a desktop switch. |
| Open a third tiled window. Focus it and press ⌃⌥⇧H, then ⌃⌥⇧L. | With the default shortcuts, the lower tile moves from right to left and back. |

**Try Mirrored in 0.4.0 or later.** With three Pinwheel tiles in their default positions, open **Settings → Layout**. Select **Pinwheel**, then choose **Mirrored** under **Pinwheel direction**. The full-height window moves to the right. The stacked pair moves to the left. Open a fourth tile to fill the bottom right. Finder should stay put. Choose **Clockwise** to flip the tiles back. This setting applies to every Pinwheel desktop. [Check compatibility](configuration.md#sharing-settings-between-versions) first if your Macs share one settings file.

**Optional desktop check.** With two ordinary desktops on the same display, follow [First launch](../README.md#first-launch) to enable the matching Control–number keys in Mission Control. Focus a test window, choose **Move focused window to** from Wahoo’s menu and pick the other desktop. Wahoo should follow it. Swipe back and check that the remaining tiles have filled the gap.

**Optional restart check.** Use two different apps with one window each. Turn on [Workspace Memory](workspace-memory.md) and choose **Keep it where it opens**. Swap the tiles and widen one. After a moment, quit one test app and reopen it on the same desktop. Check that both windows return to the sides and sizes you picked.

## Share what you saw

Open **Settings → General → Diagnostics → View Summary…** and note the **exact version** before upgrading. Review the text before choosing **Copy Summary**. Sharing it is optional. Nothing is submitted automatically.

- [Report a bug](https://github.com/VheissuLabs/Wahoo/issues/new?template=bug.md) with one problem per issue. Include the version, steps, expected result and what happened. For a slow launch, include the approximate delay and how many windows were already tiled.
- [Share a successful or partial check](https://github.com/VheissuLabs/Wahoo/issues/new?template=compatibility.md) to help us track different Macs, displays and macOS versions. Mark anything you skipped.

GitHub issues are public. A sketch like `A | B` is enough. Leave out real titles, private screenshots, logs, file paths and configuration files.

## Update or stop

**For a new build**, quit Wahoo. Run `brew upgrade --cask vheissulabs/tap/wahoo` if you used Homebrew, or replace Wahoo in Applications from the [latest DMG](https://github.com/VheissuLabs/Wahoo/releases/latest). Reopen it and check the version in General. If a problem persists, add the new version to the same issue.

**To remove Wahoo**, use **General → Workspace Memory → Forget…** first if you want to delete saved arrangements. Quit Wahoo, then run `brew uninstall --cask wahoo` or move the direct download from Applications to the Trash. Your [configuration file](configuration.md) stays in place. You can remove Wahoo from Accessibility in System Settings.

[More checks](compatibility.md#a-five-minute-check) · [Troubleshooting](troubleshooting.md) · [All shortcuts](shortcuts.md)
