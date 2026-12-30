# Use Wahoo from Raycast

Search for **Move Window to Desktop 4** in Raycast, or give it a Raycast hotkey. The focused window moves to your existing Desktop 4, Wahoo follows it and the tiles you left behind close the gap.

Wahoo bundles [Raycast Script Commands](https://manual.raycast.com/script-commands). There’s nothing to download from the Raycast Store. You can use the commands with keyboard shortcuts turned off in Wahoo. Raycast is optional.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="raycast-dark.png">
  <img src="raycast-light.png" alt="The Raycast pane with the enable switch, Copy Folder Path button and setup instructions" width="824">
</picture>

## One-time setup in Raycast 2

1. Move Wahoo to its permanent location, normally **Applications**. Open it, allow Accessibility, and [set up your desktops](../README.md#install).
2. In **Wahoo → Settings → Raycast**, turn on **Enable Raycast commands**. Click **Copy Folder Path**.
3. Open Raycast and press **⌘,** for [Settings](https://manual.raycast.com/settings). Press **⌘F** and type `Script Commands`. Select **Script Commands** in the sidebar. Make sure the switch at the top right is on.
4. Click **+** next to **Script Folders**. In the folder picker, press **⇧⌘G**, paste the path with **⌘V** and press **Return**. Select the **Raycast** folder and click **Add**. For a standard install the path is `/Applications/Wahoo.app/Contents/Resources/Raycast`.
5. Go back to Raycast’s main search. Run **Open Wahoo Settings**. Wahoo should bring Settings forward without moving your windows.

**Already set up?** If the Wahoo folder is listed, leave it in place. Run **Reload Script Commands** in Raycast if a command is missing. In **Settings → Script Commands**, check that the switch at the top and the checkbox next to the command are both on. Wahoo’s own **Enable Raycast commands** switch gives the scripts permission to run actions. Adding the folder separately makes them appear in Raycast search.

**Using the older Raycast interface?** In Raycast 1, go to **Settings → Extensions → + → Add Script Directory**. Follow the folder picker and test steps above.

Use **Show in Finder** to inspect the bundled scripts. Keep the directory inside the app. The scripts locate Wahoo relative to their own path, and editing files inside a signed app can invalidate its signature. If you move the app, add the new path in Raycast.

## Commands to try

In Wahoo 0.5.0 or later, open **Settings → Raycast → Available Actions** to browse the available commands. Expand **Desktops and displays**, **Arrange windows**, **Current desktop layout**, **Window rules** or **Layouts and Settings**. You can also press **⌘F** in Settings and search for `Raycast swap tile left` to reveal that command. Browsing works with the integration off. Run the actual command from Raycast.

| Search in Raycast | What it does |
| --- | --- |
| **Move Window to Desktop 1** through **9** | Take the focused window to an existing desktop on this display and follow it |
| **Move Window to Next Display** or **Move Window to Previous Display** | Send it to the desktop open on the neighboring screen |
| **Switch to Desktop 1** through **9** | Change desktops while leaving windows where they are |
| **Focus Window Left**, **Down**, **Up** or **Right** | Focus a nearby window |
| **Swap Tile Left**, **Down**, **Up** or **Right** | Exchange positions with a neighboring tile |
| **Stack Window at Bottom Left** or **Right** | Put the focused tile below another in [three-window Pinwheel](shortcuts.md#make-the-left-column-a-stack) |
| **Toggle Floating Window** | Float or retile the focused window for this session |
| **Make Tile Wider**, **Narrower**, **Taller** or **Shorter** | Move a shared divider in small steps |
| **Maximize or Restore Tile** | Fill the work area or return to the previous split |
| **Undo Layout Change** | Reverse the last local layout edit on this desktop and display |
| **Use Pinwheel Layout**, **Use Dwindle Layout**, **Use Tall Layout**, **Use Wide Layout**, **Use Centered Layout** or **Use Scroll Layout** | Change the saved default. [Desktop overrides](configuration.md#a-different-layout-on-one-desktop) stay in place |
| **Make Window Primary** | Swap the focused tile with the [primary pane](configuration.md#primary-panes) in Tall, Wide or Centered |
| **Use Pinwheel on Current Desktop** (also Dwindle, Tall, Wide, Centered and Scroll) | Save a layout for just the current desktop |
| **Float Current Desktop** | Leave windows free to move and resize on this desktop |
| **Reset Current Desktop Layout** | Remove this desktop’s override and follow the global default |
| **Always Float This Title** or **Always Tile This Title** | Save the focused window’s exact title for this app, including any document name |
| **Reset This Title Rule** | Remove only the exact-title rule. Wildcards and app rules still apply |
| **Toggle Pause** | Pause window management and release Wahoo shortcuts, or resume and retile |
| **Open Wahoo Settings** | Open the Settings window |

For example, run **Use Scroll on Current Desktop** on Desktop 4 and **Float Current Desktop** on Desktop 2. **Use Pinwheel Layout** then changes the default for desktops without overrides. These desktop and title commands, and **Toggle Pause**, can take hotkeys in Raycast even though they have no Wahoo shortcut slots.

Each action has one Raycast command, even if you assign [two Wahoo shortcuts](shortcuts.md#use-two-shortcuts-for-one-action). For example, both ⌥H and ⌥← correspond to **Focus Window Left**. See the [full list of command names and IDs](reference.md).

**Use Pinwheel Layout** keeps the original script filename so existing shortcuts can find it. The command ID is now `layout.pinwheel`. Scripts that send `layout.fib` still work. In 0.4.0 and later, the same command uses your saved [Pinwheel direction](configuration.md#pinwheel-direction).

## Choose who owns each key

For Raycast to handle all your hotkeys, choose **Shortcuts → Presets → Raycast** and review the changes before applying them. The preset releases Wahoo’s shortcuts without changing the local command permission. Follow the setup steps above to enable commands.

For Raycast to handle ⌃⇧5, open **Wahoo → Settings → Shortcuts → Move window and follow** and uncheck **⌃⇧5** on the **Desktop 5** row. The Classic preset uses **⇧⌘5** instead. A second Wahoo shortcut on that row can stay enabled. In Raycast, assign the freed hotkey to **Move Window to Desktop 5**. You can also turn off an entire shortcut group. Keep Wahoo running and leave Control–5 assigned to Mission Control.

In a dotfile, the equivalent is

```json
{
  "raycastCommands": true,
  "disabledKeys": ["move.5"]
}
```

## What runs locally

The switch is off by default. Turning it on lets local processes in your login session request Wahoo’s predefined actions. The running app performs the window operations with its existing permissions. A command names an action, without a window title or a custom script to execute. Turn the switch off to stop accepting commands. Remove the directory from Raycast if you also want the entries to disappear from search.

You can use the same actions from Terminal. The first command prints the list. The second example moves the **currently focused window**, which may be Terminal itself.

```sh
/Applications/Wahoo.app/Contents/MacOS/Wahoo --list-actions
/Applications/Wahoo.app/Contents/MacOS/Wahoo --action move.4
```

If a move fails, check that Wahoo is running, commands are enabled and Wahoo is unpaused. Confirm the destination exists, the corresponding Control–number shortcut works, and the window belongs to a single ordinary Space. [Troubleshoot desktop moves](troubleshooting.md#the-window-stays-on-the-original-desktop).

[Back to Wahoo](../README.md)
