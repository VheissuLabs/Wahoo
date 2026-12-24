# Keyboard shortcuts

Open the four-tile menu and choose **Settings → Shortcuts**. **Toggle floating** and **Open Settings** are at the top of the list. Click a keycap to change a shortcut. Click the **+** in an empty slot to record one.

Click the arrow beside a group to reveal its actions. The **Primary** and **Secondary** columns show each action’s shortcuts side by side. Each checkbox controls one key combination. The switch on the group row controls every assigned shortcut in that group.

In Wahoo 0.5.0 or later, press **⌘F** inside Settings and search for an action, its [configuration ID](reference.md) or a current combination. Try `bottom left`, `stack.left` or `ctrl+option+shift+h`. Press **Return** to jump to the action. Wahoo expands its group if needed. You can also type modifier keys in another order. If another shortcut uses ⌘F, click the search field in the sidebar.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="shortcuts-dark.png">
  <img src="shortcuts-light.png" alt="Shortcuts on a fresh installation with Mission Control switching, Control–Shift window moves and both sets of focus keys" width="824">
</picture>

## Use two shortcuts for one action

Starting in 0.6.0, every action has a **Primary** and a **Secondary** shortcut. Either one works by itself, even when the other is empty or switched off.

**Try it with a keyboard layer.** Expand **Focus a window**. With Wahoo’s defaults, **⌥H** and **⌥←** both focus the window on the left. If your layer turns H into ←, hold Option and use H on either layer. The other three directions work the same way. Wahoo receives the combination your keyboard sends.

**Add an alternate for a corner move.**

1. Expand **Stack in a lower corner**. Find **Bottom left**.
2. Click **+** under **Secondary**. Press **⌃⌥⇧←**, then choose **Save**.
3. With three Pinwheel tiles, use either **⌃⌥⇧H** or **⌃⌥⇧←** to place the focused tile at bottom left.

Uncheck a combination to release it without losing the assignment. To remove the alternate, click it, choose **Clear Shortcut**, then **Save**. For a slot with a built-in binding, use **Restore Default** or switch it off.

Search finds both shortcuts. To give Settings itself a shortcut, click **+** beside **Open Settings**. In 0.6.0, expand **Wahoo Settings** first and click **Add**. [See both IDs for all 44 actions](reference.md).

## Change a single shortcut

1. Expand **Stack in a lower corner**.
2. Click the **Primary** key combination beside **Bottom left**.
3. Press your preferred shortcut. Try Control–Option–Shift–J.
4. Choose **Save**. Try it on a desktop with three tiled windows in Pinwheel.

Wahoo listens for the new combination only inside its recorder. **Escape** or **Cancel** leaves the previous binding alone. If you switch away while recording, the recorder closes. **Restore Default** previews the original combination for that slot. Choose **Save** to keep it.

## Leave Command–number free

On a fresh install of Wahoo 0.8.1 or later, **⌃1–9** switches desktops through Mission Control and **⌃⇧1–9** moves the focused window and follows it. This leaves **⌘1–9** available for actions like switching browser tabs and **⇧⌘3–5** available for screenshots. The optional **Switch desktops** group starts off.

An upgrade keeps your current bindings. To change only the desktop keys and keep your other shortcuts, follow these steps.

1. Enable **Switch to Desktop** for each desktop in **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**. Keep the Control–number combinations there. Wahoo reserves those for macOS.
2. In **Wahoo → Settings → Shortcuts**, turn off **Switch desktops**. That releases both Wahoo slots in this group. To keep a custom alternate, expand the group and uncheck only the Command bindings.
3. Expand **Move window and follow**. For each desktop, click the primary keycaps, choose **Restore Default** and **Save**. Starting in 0.8.1 the default for Desktop 3 is **⌃⇧3**. Check the box beside each binding you want active.
4. Check secondary slots and any custom bindings for the same keys. Press **⌘F** in Wahoo Settings and search for `cmd+3` or `shift+cmd+3` to find a saved binding. An unchecked shortcut stays available to other apps.

If you keep Wahoo in your dotfiles, you can [edit the desktop keys together](configuration.md#desktop-shortcuts).

## Start from a preset

Choose **Shortcuts → Presets**. Review the proposed behavior, then select **Apply Preset**. A preset replaces your custom and disabled keys in one edit. It leaves rules, layout and the Raycast permission unchanged. You can edit any key afterward.

| Preset | Desktop keys | Focus and swap |
| --- | --- | --- |
| **Wahoo** | Mission Control’s Control–number to switch, Control–Shift–number to move | Option–H/J/K/L or Option–arrows to focus. Option–Shift–H/J/K/L to swap |
| **Classic** | Command–number to switch, add Shift to move | Same as Wahoo. Restores the original desktop keys from 0.8.0 and earlier |
| **Vim** | Control–Option–number to switch, add Shift to move | Same letter keys. Releases the arrows and leaves Command–number free |
| **Raycast** | Releases all Wahoo bindings | Tiling and mouse controls continue. [Enable commands](raycast.md) separately |

The Wahoo, Classic and Vim presets share the same corner and floating keys. Presets use the existing `shortcuts` and `disabledKeys` fields in your [dotfile](configuration.md).

In the same menu, **Reset Keys** restores the default combinations, turns off the optional ⌘1–9 bindings and keeps disabled shortcuts off. **Enable All** turns every assigned binding back on, including those optional desktop keys, and preserves your custom keys.

## Make the left column a stack

Start with three tiled windows in **Pinwheel** using its default clockwise order and focus 3. Press **⌃⌥⇧H** to put it below 1. Window 2 gets the full right column. Use **⌃⌥⇧L** to put 3 back below 2.

```text
      Default                  ⌃⌥⇧H                   ⌃⌥⇧L
┌────────┬────────┐     ┌────────┬────────┐     ┌────────┬────────┐
│        │   2    │     │   1    │        │     │        │   2    │
│   1    ├────────┤  →  ├────────┤   2    │  →  │   1    ├────────┤
│        │   3    │     │   3    │        │     │        │   3    │
└────────┴────────┘     └────────┴────────┘     └────────┴────────┘
```

The command always targets the focused tile. Both shortcuts work in either [Pinwheel direction](configuration.md#pinwheel-direction). If the chosen column is already split, it exchanges the focused tile with the bottom slot. Pressing the same shortcut again keeps that tile in place. A fourth window fills the unused corner. Floating chat windows can stay open while you do this.

The mouse equivalent is to drag a stacked tile by its title bar onto the lower third of the tall tile. Dropping on the middle third swaps them. The upper third gives you a top slot.

## Choose a layout or a primary window

In **Settings → Shortcuts → Choose default layout**, click **+** beside any of the five layouts. These keys set the saved default. Desktops with a [specific layout](configuration.md#a-different-layout-on-one-desktop) keep their own choice.

In Tall, Wide or Centered, focus a secondary tile and choose **Arrange window → Make primary** in the menu bar. The two windows exchange places. **Undo layout change** puts them back. You can bind this action in **Shortcuts → Arrange window**. All six actions start unassigned.

For example, try Control–Option–T for Tall, Control–Option–P for Pinwheel and Control–Option–Return to make the focused window primary.

```json
{
  "shortcuts": {
    "layout.tall": "ctrl+option+t",
    "layout.pinwheel": "ctrl+option+p",
    "makePrimary": "ctrl+option+return"
  }
}
```

## Resize, maximize or undo

Open **Arrange window** in the menu bar, use a [Raycast command](raycast.md) or assign your own shortcuts. In **Settings → Shortcuts**, expand **Resize a tile** or **Arrange window**. Click **+** and save a combination. **Clear Shortcut** followed by **Save** releases it again. These actions start unassigned.

- **Wider**, **Narrower**, **Taller** and **Shorter** move the nearest available divider by 5% of the work area's width or height. A neighboring window can limit the step when it reaches its minimum size.
- **Maximize tile** expands a tile within the usable desktop, leaving the other windows in place behind it. Choose **Restore tile** or repeat the shortcut to bring back the split. Focusing another tile on the same desktop also restores the arrangement. A floating chat window can take focus without ending maximize.
- **Undo layout change** reverses the latest swap, corner move, resize, float, retile or maximize change on that desktop and display. Each has one undo step in memory. A change to the group of windows, display geometry or layout can clear it. Desktop moves and saved settings are outside this history.

For example, these dotfile bindings use Control–Option–Command with H/L, K/J, M and Z.

```json
{
  "shortcuts": {
    "resize.narrower": "ctrl+option+cmd+h",
    "resize.wider": "ctrl+option+cmd+l",
    "resize.taller": "ctrl+option+cmd+k",
    "resize.shorter": "ctrl+option+cmd+j",
    "toggleMaximize": "ctrl+option+cmd+m",
    "undoLayout": "ctrl+option+cmd+z"
  }
}
```

## Move between displays

On a Mac with two screens, focus a resizable window and choose **Move focused window to → Other display**. With three or more displays, choose **Previous display** or **Next display**. The order wraps from left to right, then top to bottom for screens at the same horizontal position.

Wahoo moves just that window to the ordinary desktop already active on the destination display. It leaves Mission Control's desktop selection alone. A tile joins the destination layout. A floating window keeps its relative position and size where possible. Wahoo checks the result with WindowServer.

Assign keys under **Move between displays** if you like. For example, try Control–Option–Command with the bracket keys.

```json
{
  "shortcuts": {
    "display.previous": "ctrl+option+cmd+[",
    "display.next": "ctrl+option+cmd+]"
  }
}
```

Use **Move window and follow** for an existing desktop on the same display. A fullscreen destination, a Dock assignment, a fixed-size window or an incomplete window list may prevent a display move.

## Defaults

The number follows the desktop label in Mission Control. If a fullscreen app sits between Desktop 2 and Desktop 3, **⌃3** still switches to Desktop 3. **⌃⇧3** moves an ordinary window there. Fullscreen windows remain outside Wahoo’s tiling and move commands.

| Keys | What happens |
| --- | --- |
| ⌃1 through ⌃9 | Switch to an existing ordinary desktop through Mission Control |
| ⌃⇧1 through ⌃⇧9 | Move the focused window there and follow it |
| ⌥H / J / K / L | Focus left / down / up / right |
| ⌥← / ↓ / ↑ / → | Focus in the arrow’s direction |
| ⌥⇧H / J / K / L | Swap with a tile in that direction |
| ⌃⌥⇧H / L | Put the focused tile at bottom left / right in three-window Pinwheel |
| ⌥⇧Space | Toggle floating for this window |

The arrows and letters share one **Focus a window** group. Each has its own checkbox. You can disable the arrows while keeping H/J/K/L. Option–Shift–arrows remain available for text selection by default.

## Resolve a conflict

- **A shortcut works in Wahoo but you need it in another app.** Disable just that binding or choose a different one. Common examples are ⌘1–9 for browser tabs, ⇧⌘3–5 for screenshots and Option–arrows for text navigation.
- **Wahoo reports a shortcut in use.** Release it in the other app or System Settings, then choose **Retry**. Other available bindings continue working. You can also change the Wahoo combination.
- **The recorder names another Wahoo action.** Remap that action first. To exchange two keys together, edit both entries in [config.json](configuration.md) and save the file once.
- **The shortcut registers but the desktop doesn't change.** The native Control–number keys must remain available to Mission Control. Wahoo shows any missing assignments at the bottom of the pane. Enable **Switch to Desktop** for each destination in macOS. The user-facing Wahoo shortcuts can still be changed independently.
- **You prefer Raycast hotkeys.** Turn off the matching Wahoo bindings and [connect the Script Commands](raycast.md). Keep Wahoo running. Pausing it suspends window actions, too.

## Edit keys in JSON

Use the [action reference](reference.md) for both IDs and supported key names. See [two shortcuts in a dotfile](configuration.md#two-shortcuts-in-a-dotfile) for an example. Combine any of `ctrl`, `option`, `shift` and `cmd` with a key using `+`. Include Control, Option or Command for ordinary keys. Function keys F1–F20 can stand alone if macOS delivers them to the app. Key names use physical positions on a US Mac keyboard. Other input sources may print different characters.

```json
{
  "shortcuts": {
    "move.5": "ctrl+cmd+5",
    "stack.left": "ctrl+option+shift+j",
    "stack.right": "ctrl+option+shift+k"
  },
  "disabledKeys": ["arrow.left", "arrow.right", "arrow.up", "arrow.down"]
}
```

Removing an entry from `shortcuts` restores the built-in binding. Leave Control–1 through Control–9 for the desktop switches Wahoo sends to macOS.

[Back to Wahoo](../README.md)
