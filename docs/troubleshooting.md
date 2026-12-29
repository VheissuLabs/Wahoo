# Troubleshooting Wahoo

Open the four-tile menu first. In normal use, the first line shows the app and its current desktop. A warning above it points to a problem Wahoo encountered. **Pause Wahoo** releases the shortcuts and suspends window management until you choose **Resume Wahoo**.

## macOS says App Update Required

If the message mentions macOS 28, it concerns [Apple’s changes to Rosetta](https://support.apple.com/en-us/102527). Wahoo 0.1.0 through 0.8.2 each ship one universal executable. Apple silicon Macs can run Wahoo natively. Forcing the Intel version during development can leave a record of Intel use even when the copy running now is native.

1. In **Activity Monitor → CPU**, find Wahoo and check **Kind**. On an Apple silicon Mac, **Apple** means the running process is native.
2. Select the app you use in Finder and press **⌘I**. The official download should show **Application (Universal)**. Check the copy in Applications if you also have a local build.
3. On macOS 27, open **System Settings → General → About → Intel-based Apps → Details**. Use **Show App in Finder** when available. The list can include recent launches of a different copy.

If Wahoo is running as **Apple** and the record points to a known Intel test, you can dismiss the alert. If the installed app runs as **Intel** on Apple silicon, quit it and open the [current release](../README.md#install) from Applications. Report any repeat warning from a normal native launch with the app version and component name. Please omit personal paths. [Compatibility checks](compatibility.md)

## I opened Wahoo and nothing happened

Wahoo lives in the menu bar. Look for a four-tile icon or open Wahoo again to show Settings. A warning triangle can point to an access problem, a configuration error or a [layout that is waiting for macOS](#a-tile-is-the-wrong-size).

Click the warning at the bottom of the Settings sidebar or at the top of the menu.

<p>
  <img src="accessibility-help.png" width="390" alt="Accessibility warning with the exact Wahoo app path and a button to open Accessibility Settings">
  <img src="configuration-help.png" width="390" alt="Config error with a specific example about outline opacity, the file path and Reload">
</p>

- **Accessibility** shows which copy needs permission. Choose **Show App** to reveal it, then **Open Accessibility Settings**. If you switched from a development build to Homebrew, check that you enabled the copy in Applications. [What this permission does](trust.md)
- **Config error** shows the error, the file path and whether Wahoo is still using the last working settings. Choose **Show File**, fix the file and save. **Reload** retries immediately.

If both problems occur, grant access first. Wahoo then shows the file error. In 0.1.0, the sidebar said **Needs attention**. Open **General** there or update Wahoo to see the clickable explanation.

1. Keep one copy of Wahoo running. Quit any other tiler that may be arranging the same windows.
2. In **System Settings → Privacy & Security → Accessibility**, enable the copy of Wahoo you use. If necessary, use **+** to select it in Applications. Wahoo watches for approval.
3. Under **Wahoo → Settings → General**, look for a problem in **Configuration**. A malformed file at startup leaves tiling idle until you repair it.
4. Try a regular, resizable window. A dialog, a native fullscreen window or an app set to float will behave differently.

Keep System Integrity Protection enabled. Wahoo runs independently of yabai and Hammerspoon.

## Command–number still switches desktops

Upgrading to Wahoo 0.8.1 or later preserves your existing shortcuts. In **Settings → Shortcuts**, turn off **Switch desktops** to give ⌘1–9 back to your apps. Mission Control still handles ⌃1–9 when enabled. [Change the move shortcuts](shortcuts.md#leave-commandnumber-free) to ⌃⇧1–9 if ⇧⌘3–5 interferes with screenshots. Check both slots for each action.

## The window stays on the original desktop

Use a resizable window that is easy to identify, then try the following in order.

| Check | What it tells you |
| --- | --- |
| Open Mission Control and find the destination | Use the number on the desktop label. As of 0.2.0, fullscreen Spaces no longer shift the numbers. Move-and-follow needs an ordinary desktop on the same display. |
| Press Control and the destination number directly | If macOS does not switch, enable **Switch to Desktop** under **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**. Set it to Control and that number. |
| Open **Settings → Shortcuts** in Wahoo | Look for a disabled key, a conflict or a missing Mission Control assignment. Use **Retry** after freeing a key. |
| Select your destination from **Move focused window to** in the menu | If this works, the move itself is available. Check the shortcut, including screenshot keys and any hotkeys owned by other apps. |
| Check **Options → Assign To** on the app’s Dock icon | Wahoo skips pinned apps and windows on multiple Spaces. Set the assignment to **None** if you want to move them freely. |
| Try one ordinary window of that app | A single-window move uses a temporary native assignment. Multiple windows require a usable title bar and a simulated drag. Wahoo looks for empty space beside the traffic lights or an exposed window title. It skips a blocked tab strip, toolbar or control. |

Wahoo follows successful moves. If you are using Raycast, also check **Settings → Raycast → Enable Raycast commands** and use the folder from the current app. [Setup instructions](raycast.md).

## A popup crosses the focus outline

**A gap extends past a rounded suggestion bar.** Versions 0.3.2 through 0.8.1 cut a rectangle out of the border to make room for small popups. That rectangle could include transparent margins around a bar.

Starting in [0.8.2](changes.md#082), the outer border sits behind the focused window and its attached panels. macOS draws their rounded corners and shadows over the border. A translucent panel may let some color show through. When a window touches the screen edge, Wahoo normally draws the whole ring in front so the window shadow can’t darken just one section. If another panel from that app crosses the border, Wahoo keeps the outer sections behind it. The shadow can then shade those sections until the panel closes. The drop target keeps its full outline.

If the line crosses a popup, include the Wahoo version, app name, which edge it covers, whether the window is tiled or floating and whether that edge touches the screen. A sketch is enough. Leave out private screenshots and message text.

## Switching tabs makes one window overlap another

In 0.3.0 and earlier, Wahoo could float a whole browser window when a tab title contained “Settings” or “Preferences”. The other tile then filled the desktop behind it. The same thing could happen with a document or a terminal title. [Update to 0.3.1](../README.md#install) to get the narrower title check.

If a window still floats, focus it and open the four-tile menu. **Tile this window** puts it back in the layout for this session. The default shortcut is **⌥⇧Space**. If only one tab triggers the change, check **This window title** for a saved rule. An [exact-title rule](configuration.md#window-rules) takes priority over **All [app] windows**.

## An app takes a moment to tile after reopening

macOS can show a window before the app is ready to answer Accessibility requests. Starting with 0.3.3, Wahoo makes a few extra checks during launch and when a visible window is missing details. While the window is unidentified, Wahoo leaves that desktop in place. The other desktops can still update.

If the delay repeats, note the app, how long the window was visible before it tiled, and whether another tiled window was already on that desktop. Include the Wahoo version from **Settings → General → Diagnostics → View Summary…** in a [bug report](https://github.com/VheissuLabs/Wahoo/issues/new?template=bug.md). You can omit window titles and screenshots.

## A saved workspace didn’t return

Open **Settings → General → Workspace Memory**. Check that **Remember window arrangements** is on and look for a warning or a saved display setup. Try the [two-app test](workspace-memory.md#try-a-6040-split) with one resizable window per app. Give Wahoo a moment to learn the positions on the visible desktop before quitting either app.

- **Different split?** Reopen the same group of tiled apps with the same layout, direction and primary pane settings. Check for other windows from the same apps, including windows on other desktops. Wahoo skips ambiguous matches.
- **Different desktop?** Choose **Return when safe** or **Return and follow**. The original desktop must still exist on the same display setup. Recreating a desktop with the same number gives it a new identity. Moving the window yourself or opening a second window cancels a pending return.
- **The app moved without you?** Select [Return and follow](workspace-memory.md#try-return-and-follow) and leave the window focused until it moves. Background apps always return quietly. If the window stays with you, check the matching **Control–number** shortcut in Mission Control. Following supports Desktop 1 through 9.
- **A window snapped back after a drag?** On 0.8.3 or later, use **Swap tiles** and drop the title bar on the new display. Let it settle on the visible destination before closing it. On a single desktop, drop over another tile to swap or hold Option to float with the default bindings. [Change a window’s home](workspace-memory.md#change-a-windows-home)
- **File warning?** If Wahoo can’t read the [local file](trust.md#what-stays-on-disk), it pauses Workspace Memory to protect the file. Make a private backup before using **Forget…**. This turns off the feature and removes all saved arrangements from Wahoo.

## Raycast can’t find Wahoo

In **Wahoo → Settings → Raycast**, turn on **Enable Raycast commands** and copy the folder path. In **Raycast 2 → Settings**, search for **Script Commands**, turn on its switch and check **Script Folders**. Add the folder if it’s missing, then run **Reload Script Commands** and try **Open Wahoo Settings**. [Step-by-step setup](raycast.md#one-time-setup-in-raycast-2)

## A tile is the wrong size

**A new tile overlaps a window that was alone on the desktop.** In 0.3.3 and earlier, an app could keep a size wider or taller than the usable desktop. Wahoo could remember that size as the app’s minimum and leave the window out of the next split. [Update to 0.3.4 or later](../README.md#install). If the app still refuses to shrink, try hiding its sidebar. When reporting an overlap, include the layout, the number of tiles and whether you just changed displays or padding.

**One window still occupies half the screen.** Update to 0.1.1 or later. In 0.1.0 an invisible panel could keep Wahoo from expanding the remaining window. A terminal window with multiple panes still counts as one window.

An app can leave an invisible window behind after you close its last window. On the active desktop, Wahoo keeps tiling other windows even if macOS cannot provide details for that invisible window. If it becomes visible, Wahoo checks it again.

**Waiting for window details** appears in Wahoo 0.2.0 when macOS has left a visible tile waiting for at least two seconds. Click the warning in the menu, or **Check layout** in Settings, to see the affected desktop numbers and any app names macOS could identify. Bring the named app forward or finish any open dialog. Wahoo retries automatically. Choose **Check Again** to retry immediately. The warning clears when the layout is ready. Other desktops can still retile.

<img src="layout-help.png" width="390" alt="Check layout explains why Desktop 3 is waiting and offers Check Again">

- After a move, Wahoo tries to retile the source desktop while it is inactive. A swipe can briefly show an older Mission Control preview. If the gap stays after the swipe, open **General → Show Log** and check the [read-only preview](#inspect-the-running-setup) below.
- A window that macOS lists only on an inactive desktop might be a real tile. Wahoo waits for a reliable window list before changing that layout. This alone does not trigger a warning.
- If an app repeatedly holds a larger width or height against a screen edge, Wahoo adjusts the divider or tries a different split. Hiding an app sidebar can lower its minimum. Drag the inside edge once to teach Wahoo the smaller size.
- After plugging in a display, give macOS time to settle. Wahoo rechecks the display geometry and retiles. Turn off **General → Refresh the Dock when a display connects** if you prefer to avoid a Dock restart.
- For a three-window corner move, select **Pinwheel** and check that there are exactly three tiled windows on that desktop and display. Floating windows do not count toward this requirement.

## The layout looks different from the preview

- **Gaps disappeared.** Check [Layout → Spacing](configuration.md#window-spacing). With the switch off, Wahoo leaves no gaps. With **Match macOS** selected, it also uses zero if tiled window margins are off in Desktop & Dock. Select **Custom** to bring back your saved numbers.
- **A desktop ignores the new layout.** Check **Settings → Layout → Desktops…**. Choose **Default** for that number to follow the gallery, keyboard and Raycast selections.
- **Centered looks like two columns.** Open a third tiled window. Wahoo uses both halves for a pair and puts the primary in the middle when the third tile arrives.
- **A different window should be primary.** Focus the tile you want and choose **Arrange window → Make primary**. This appears for secondary tiles in Tall, Wide and Centered. A floating window must be tiled first.
- **The primary is smaller than the slider suggests.** The percentage applies after margins and gaps. App minimum sizes can limit it. When a stack cannot fit, Wahoo tries extra columns or rows and then other splits. The gallery illustrates the layout without any app-specific size constraints.

## A move between displays failed

Wait for the screens to settle and check that the destination is showing an ordinary desktop. The number shortcuts move within the current display. Use **Move focused window to → Other display** or [assign a display shortcut](shortcuts.md#move-between-displays). Test with a resizable window and check its Dock assignment. If the new tile cannot fit alongside the existing windows, try floating the window first.

If the screen arrangement changes while the Mac is locked, let the desktop finish returning after unlock. Wahoo waits for a usable session before retiling.

## A window keeps floating

Check **Window Rules** for an app, wildcard or exact-title rule. To tile one window, choose **Tile this window** in the menu or Option-drag its title bar to a side edge. Change the app’s rule to **Tile** to make it stick for future windows. Fixed-size windows always float.

## I can't see an outline

In **Layout → Outlines**, verify that the relevant switch is on and opacity is above zero. **Hide when alone** applies only to focus. Visible floating windows count. During a drag the drop outline takes priority and only appears over a valid slot.

## Inspect the running setup

For a bug report, open **Settings → General → Diagnostics → View Summary**. Review the text, then choose **Copy Summary** if you want to share it. Wahoo copies exactly what you saw, even if the desktop changes during review. Reopen the summary to refresh it.

**Mission Control still detected** appears after 30 seconds of consecutive detections. Exit Mission Control to resume tiling. If the warning persists on an ordinary desktop, check the last scan in the support summary.

<img src="support-review.png" width="405" alt="Support summary showing version, display and layout details and status counts with a Copy Summary button">

The summary includes the running app architecture. An Intel build can run on Apple silicon through Rosetta, so mention your Mac’s chip separately if relevant. The summary excludes app names, window titles, paths, keyboard combinations, rules and log messages. Nothing is uploaded. [What Wahoo reads and saves](trust.md)

**Layout deferred** in the preview means Wahoo skipped that desktop because some windows could not be inspected. The preview lists known app names for active desktops immediately. The menu waits two seconds before showing a warning for a visible tile.

**Tiling active** means Wahoo has permission, loaded its configuration and is running with tiling enabled. **Last scan** shows where the last scan stopped or how many visible windows made it through each step. Wahoo checks candidate windows for standard, resizable windows and assigns tile targets according to your rules. Matching frames counts windows within one point of their target. Apps that resize in fixed increments can fall outside that tolerance.

If nothing tiles, open an ordinary Safari window and a Terminal window side by side on the same desktop, then reopen the summary. Desktop switching shortcuts can stay disabled for this check.

For a standard install, use the following read-only commands in Terminal.

```sh
app=/Applications/Wahoo.app
bin="$app/Contents/MacOS/Wahoo"
"$bin" --check-config
"$bin" --doctor
"$bin" --preview
"$bin" --check-menu
open -g -n -W "$app" --args --verify-native
```

- `--check-config` validates the JSON, names, ranges and bindings.
- `--doctor` prints the installation type, layout, displays, Space IDs, enabled desktop keys and permissions seen by the calling process. Homebrew detection looks for the running copy in the standard Wahoo cask directories or the `HOMEBREW_PREFIX` and `HOMEBREW_CASKROOM` environment paths. If you use a custom prefix and Wahoo cannot see it, keep updating with Homebrew.
- `--preview` compares actual frames with a fresh layout calculation. It reports the total number of affected desktop and display pairs and lists active desktop numbers when window details are missing. It leaves windows in place and skips saved workspaces. Temporary floats and custom splits can differ from this fresh calculation.
- `--check-menu` builds the menu and prints its entries without invoking an action.
- `--verify-native` checks Wahoo’s own Accessibility and event-posting permissions when launched by macOS. This matters because shell diagnostics can inherit the terminal’s permissions. See the last entry in `~/Library/Logs/Wahoo.log`.

Wahoo depends on private macOS interfaces for native Space membership and window identifiers. A macOS update can change their behavior. [Report an issue](https://github.com/VheissuLabs/Wahoo/issues/new/choose) with the Wahoo version, macOS version, display setup, number of app windows, and the steps to reproduce it. Review logs, rules and menu output for private app names, paths and window titles before sharing.

[Back to Wahoo](../README.md)
