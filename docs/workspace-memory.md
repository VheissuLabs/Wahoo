# Workspace Memory

Give your editor a little extra room. Put your terminal on the right and park Messages near the bottom of the display. When you quit the terminal, the editor still fills the screen. When the terminal reopens, Wahoo can put the two apps back on their original sides and restore the divider.

Workspace Memory is optional and starts **off**. It works with all five layouts and uses the same Accessibility permission as normal tiling.

## Turn it on

1. Open **Wahoo → Settings → General**. You can also press **⌘F** in Settings and search for `Workspace Memory`.
2. Turn on **Remember window arrangements**.
3. Choose what should happen when an app opens elsewhere and click **Turn On**.

| Choice | What happens |
| --- | --- |
| **Keep it where it opens** | Wahoo can restore an arrangement on the current desktop and display. It leaves each app on the desktop and display where it opens. |
| **Return it to its saved desktop when safe** | Wahoo can also move a single window to its saved desktop or display. Your view stays on the current Space. |

Change this choice under **When an app opens elsewhere**. It applies to all apps and persists across launches. Canceling the first prompt leaves Workspace Memory off.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="memory-general-dark.png">
  <img src="memory-general-light.png" width="824" alt="General settings with Workspace Memory enabled, Return when safe selected and two saved display setups">
</picture>

## Try a 60/40 split

1. Open one resizable window in each of two different apps on the same ordinary desktop.
2. Swap them by dragging one title bar over the other. Use **Arrange window → Make tile wider** twice on the left window, or drag the divider to the width you like.
3. Give Wahoo a moment to save. Quit one test app and let its neighbor fill the desktop.
4. Reopen the app. When both windows are available, check their sides and the divider. Move either window again to teach Wahoo the new arrangement.

Wahoo learns automatically from settled, visible desktops. It keeps different groups of tiled apps separately. The old group can come back even after you spend a day working with one app closed. A missing app never gets an empty placeholder.

## What comes back

- **Tiles.** Wahoo remembers the app order, manual swaps, custom dividers, primary window and a hand-placed Pinwheel stack. The tiled apps must match the saved group. Your current layout, Pinwheel direction, primary pane settings, window rules, gaps and margins still apply.
- **Floating windows.** Wahoo scales the saved size and position to the usable desktop. Dragging the window afterward gives it a new position. To keep an app floating after a relaunch, use an [app rule](../README.md#window-rules). A temporary float remains specific to the original window.
- **Display setups.** A laptop alone and the same laptop connected to a monitor have separate arrangements. Wahoo matches the connected displays and each ordinary Space by identifier. A different Space with the same desktop number is a different destination. With separate Spaces, another display must already be showing the destination desktop for a cross-display return.
- **After login.** Wahoo works as apps open. It can restore a matching arrangement after a restart if macOS still identifies the same displays and Spaces. It leaves opening apps, tabs, documents and terminal sessions to you and macOS.

## When Wahoo leaves a window alone

Wahoo waits briefly for launch windows to settle before attempting a return. It checks the window owner, Space membership and available room again. It never follows a returning window, creates a Space or simulates a drag for a remembered move. Move the window yourself afterward and Wahoo learns the new location.

If two windows belong to one app, Wahoo cannot tell which is which by app ID. It skips that app and any saved tile group that depends on it. Normal tiling still works. Window titles never serve as an identity.

Fullscreen, pinned, fixed-size and multi-Space windows, missing desktop details and extra app windows can prevent a return. A missing native Space identifier also prevents recognition. If a saved layout no longer fits, Wahoo uses its usual layout rules.

## Turn it off or clear it

Turn off **Remember window arrangements** to stop saving and restoring. The saved file stays on this Mac. Choose **Forget… → Forget Workspaces** to turn the feature off and delete all saved display setups. Your current windows, rules and keyboard shortcuts stay in place.

Only the [mode](configuration.md#workspace-memory) goes into your portable settings. The separate local file holds app bundle identifiers, display and Space identifiers, layout choices and window geometry. It excludes titles, process and window numbers, document paths and screen contents. It can still reveal which apps you use. [File location and retention](trust.md#what-stays-on-disk)

[Back to Wahoo](../README.md)
