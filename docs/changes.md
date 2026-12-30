# What changed in Wahoo

## 0.12.0

[Download Wahoo 0.12.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.12.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Right-click the menu bar icon to open Settings.** If Settings is already open, Wahoo brings it forward. A regular click still opens the menu.

**Find desktop layouts directly under Layout.** Appearance now groups spacing and outlines together. Mouse controls are in General.

**Follow reopened windows sooner.** Return and follow skips the 750 ms wait once Wahoo confirms the reopened window has focus. Background returns still wait for launch windows to settle.

**Stop Terminal from bouncing between tiled and floating.** Exact-title rules for Apple Terminal ignore the trailing grid size. Exact titles still take priority over wildcards and app-wide rules.

Existing settings carry over. If multiple Terminal rules differ only by grid size, the last one in the file wins.

## 0.11.0

[Download Wahoo 0.11.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.11.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Choose a layout for the current desktop.** Open **Layout** in the menu bar to set an override. Try Float on Desktop 2, Pinwheel on Desktop 3 and Scroll on Desktop 4. Choose Default to follow the global layout again. Set the global layout and review all desktops under **Settings → Layout**.

**Remember a window by title.** The menu’s Float and Tile actions now save the exact title for that app, which can include a document name. Manage rules under **Settings → Window Rules**. Use ⌥⇧Space for a temporary change. Pause is in the Settings sidebar, and Resume appears in the menu while paused.

**12 new Raycast commands** bring the total to 57. Set or reset the current desktop layout, save or clear an exact-title rule, or toggle pause. Existing layout commands still change the global default. Run **Reload Script Commands** in Raycast to refresh the list.

Existing settings carry over. Remove Float desktop overrides before using the configuration with Wahoo 0.10.6 or earlier.

## 0.10.6

[Download Wahoo 0.10.6](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.6) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

The focus outline now follows square corners and matches the radius of rounded windows when macOS reports a single radius. This keeps the outline visible around square corners. No settings changes or additional permissions are needed.

## 0.10.5

[Download Wahoo 0.10.5](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.5) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

Wahoo keeps tiling the active desktop when an app leaves an unreadable offscreen window behind after you close its last visible window. Wahoo still waits for details about visible windows and checks inactive desktops separately. No settings changes are needed.

Thanks to [Emmett Naughton](https://github.com/enaughton) for [#2](https://github.com/VheissuLabs/Wahoo/pull/2).

## 0.10.4

[Download Wahoo 0.10.4](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.4) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

Wahoo reclaims space macOS can leave reserved for an auto-hidden Dock. Tiles and outlines now use the same screen edge before your padding is applied.

## 0.10.3

[Download Wahoo 0.10.3](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.3) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

The focus outline now stays above the window shadow when it reaches a screen edge, avoiding a change of shade where the corner meets the side. Wahoo still makes room for overlapping suggestion panels.

If Wahoo detects Mission Control continuously for 30 seconds, a warning explains why tiling is waiting.

## 0.10.2

[Download Wahoo 0.10.2](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.2) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

Wahoo now ignores a Dock window that can stay visible after Mission Control closes and keep tiling paused on macOS 27.

## 0.10.1

[Download Wahoo 0.10.1](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.1) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

Wahoo now requires macOS 26 or later. Version 0.10.0 remains available for Macs running macOS 14 or 15.

On macOS 26, Wahoo could mistake the ordinary desktop for Mission Control and suspend tiling indefinitely. Wahoo now checks the Dock window that appears during Mission Control on Tahoe.

Ordinary resizable windows now tile by default across all apps. This also applies on upgrade. Saved rules still take priority. To keep an app such as Finder or Slack floating, choose **Settings → Window Rules → Add Rule**, select the app and choose **Float**.

Dragging an inside edge of a tiled Terminal window adjusts the neighboring tile even when Terminal rounds its size to the character grid.

The support summary now reports the last scan and how many windows match their tiles. The local layout preview identifies deferred desktops and lists known apps with missing window details.

## 0.10.0

[Download Wahoo 0.10.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Scroll** joins the six layout previews in Settings → Layout. Choose **Columns** to move through a horizontal strip or **Full Width** to give every tiled window the entire work area without creating fullscreen Spaces.

Use **⌥← / ⌥→** to switch windows and **⌥⇧H / ⌥⇧L** to reorder them. Scroll supports desktop overrides, Workspace Memory, custom shortcuts and Raycast.

Full Width works across displays. Columns leaves a narrow edge of parked windows visible and uses Dwindle while multiple displays are connected.

The menu bar icon no longer shows ⌘, and ⌘Q beside Settings and Quit. Both shortcuts still work when Wahoo Settings is active.

Your default layout stays unchanged. If you share configuration files, upgrade all copies before saving Scroll settings. Versions through 0.9.1 cannot read those settings.

## 0.9.1

[Download Wahoo 0.9.1](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.9.1) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Mission Control** now hides the focus outline while windows shrink. When the same focused window returns to its original position and size, the outline can reappear before macOS finishes dismissing the overview. Wahoo pauses tiling during the overview so thumbnails do not change your layout.

No configuration changes are required.

## 0.9.0

[Download Wahoo 0.9.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.9.0) or upgrade with Homebrew. Quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Focus outlines stay aligned during desktop switches.** Wahoo now accounts for the horizontal slide when you swipe between Spaces, so the outline follows the window through the animation.

**Match changing window titles.** Choose **Settings → Window Rules → Add Rule**, select an app and pick **Wildcard title**. A `*` matches any amount of text. For example, `Settings - *` matches General, Server and Terminal settings in Rex. Exact titles take priority over wildcard patterns, then app rules. Existing exact titles keep their literal asterisks.

Rex Settings now floats by default as you switch panes. The Rex client stays tiled unless you override it.

**Maximize a tile with a drag.** In **Settings → Layout → Mouse**, enable **Drag to the top edge to maximize**. Drag a title bar to the top of the same display and release when the outline fills the work area. Drag down and release to restore the split. You can also restore it with your existing maximize shortcut.

**Double-click to maximize or restore** is a separate option for empty space on standard title bars. Set the title bar double-click action to **Do Nothing** in **System Settings → Desktop & Dock** first.

Both options start off. If you share your configuration, update every Mac to 0.9.0 or later before enabling either option or saving wildcard rules. Earlier versions reject the new keys.

## 0.8.4

[Download Wahoo 0.8.4](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.8.4) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

Wahoo uses less CPU when checking open windows. It reads window details directly from macOS and reuses the list of visible apps while the window inventory stays the same.

Drag previews skip an extra window lookup when a drop target is already highlighted. Window checks and previews run at the same intervals as before.

Your settings, shortcuts and permissions stay the same.

## 0.8.3

[Download Wahoo 0.8.3](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.8.3) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Follow an app when you reopen it.** In **Settings → General → Workspace Memory**, choose [Return and follow](workspace-memory.md#try-return-and-follow). If the window still has focus when Wahoo moves it, you go to its saved desktop too. Background windows return quietly. If the matching Control–number shortcut is unavailable, Wahoo keeps the focused window with you.

**Keep a window where you drop it.** A brief gap in the window list during a desktop move could make the same window look newly opened. Wahoo now recognizes it across that gap. With **Swap tiles**, you can also [drop a title bar onto another display](workspace-memory.md#change-a-windows-home) while most of the tile is still on the first one.

Existing choices stay in place and Workspace Memory still starts off. The new [`"follow"` setting](configuration.md#workspace-memory) needs Wahoo 0.8.3 or later on every Mac sharing your file.

## 0.8.2

[Download Wahoo 0.8.2](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.8.2) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Keep the focus border continuous around suggestions.** Wahoo draws the outer border behind the window and its attached panels. A rounded suggestion bar can cover the line right up to its corners without leaving a rectangular gap. Wahoo no longer polls for popups. [Screen edges and translucent panels](troubleshooting.md#a-popup-crosses-the-focus-outline)

The change applies to tiled and floating windows. It keeps your outline color, opacity, shortcuts and window rules. No new permission is required.

## 0.8.1

[Download Wahoo 0.8.1](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.8.1) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Keep Command–number for your apps.** New installs use Mission Control’s **⌃1–9** to switch desktops and Wahoo’s **⌃⇧1–9** to move a window and follow it. Browser tabs and screenshot shortcuts keep their usual keys. Enable **Switch to Desktop** under **System Settings → Keyboard → Keyboard Shortcuts → Mission Control** for each desktop you use.

**Existing bindings stay in place.** Upgrades keep your shortcuts, including disabled and secondary bindings. To opt in, [change just the desktop keys](shortcuts.md#leave-commandnumber-free) or choose **Shortcuts → Presets → Wahoo** to reset all bindings. **Classic** gives you the original Command shortcuts.

## 0.8.0

[Download Wahoo 0.8.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.8.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Bring back a favorite split.** In **Settings → General → Workspace Memory**, turn on **Remember window arrangements**. Swap two tiles and give one a little more room. Quit either app and its neighbor fills the desktop. When both apps are back, Wahoo can [restore their sides and divider](workspace-memory.md#try-a-6040-split). It also remembers floating positions and keeps separate arrangements for each display setup.

**Decide where reopened windows belong.** Keep apps where they open or let Wahoo return a single window to its saved desktop or display without switching your view. Wahoo remembers your choice for all apps and skips ambiguous matches. Memory starts off and uses the existing Accessibility permission. Saved arrangements [stay on this Mac](trust.md#what-stays-on-disk). If you share settings with an older Wahoo version, [check compatibility](configuration.md#sharing-settings-between-versions) before enabling it.

**Connect Raycast 2.** [Settings → Raycast](raycast.md#one-time-setup-in-raycast-2) walks you through both switches, adding Wahoo’s folder under **Script Folders**, and testing with **Open Wahoo Settings**. Existing connections and all 44 commands carry over.

## 0.7.0

[Download Wahoo 0.7.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.7.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Navigate Settings with Back and Forward.** All six panes use the macOS sidebar, toolbar and grouped controls. Use **⌘[** and **⌘]** to revisit panes. Press **⌘F** to [find a setting](../README.md#find-a-setting) or **Escape** to leave search. Drag the sidebar divider to resize it or double-click to restore its width.

**Compare layouts at a glance.** With up to four preview windows, all five layouts fit in one row. Move the slider to five or more windows and the previews expand into two rows so you can read the smaller tiles.

**Turn spacing on or off.** In [Layout → Spacing](configuration.md#window-spacing), turn the switch off for zero gaps and margins. Turn it back on to use **Custom** or **Match macOS**. Wahoo remembers your custom values in both modes.

**Edit shortcuts in one list.** [Shortcuts](shortcuts.md) puts **Toggle floating** and **Open Settings** at the top. Click the keycaps to change a binding or **+** to add one. The recorder shows which action and slot you’re editing. Uncheck one combination to release it or use the group switch to turn off every assigned shortcut in the group.

Your current bindings, disabled keys and custom spacing carry over. No new permissions are required. If you sync your settings with an older copy, [check file compatibility](configuration.md#sharing-settings-between-versions) before turning off spacing or selecting Match macOS.

## 0.6.0

[Download Wahoo 0.6.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.6.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Use two shortcuts for the same action.** Open [Shortcuts → Focus a window](shortcuts.md#use-two-shortcuts-for-one-action) to see the letter and arrow keys side by side. Set, search or disable each shortcut independently. All 44 actions support two combinations, including **Open Settings**. Raycast keeps one command per action.

**Choose the width of the Settings sidebar.** Drag the divider to resize it and double-click to restore the default. Wahoo remembers the width on this Mac and makes room for controls in smaller windows.

Your current shortcuts, disabled keys and permissions carry over from 0.5.0. The new slots start empty. If you share a dotfile with an older Mac, [check which IDs it accepts](configuration.md#sharing-settings-between-versions) before adding new bindings.

## 0.5.0

[Download Wahoo 0.5.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.5.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Find a setting with ⌘F.** Search for a control, a configuration field, an action or its current key combination. Use the arrow keys and Return to [jump to the result](../README.md#find-a-setting). Escape brings back your previous view.

**See the change as you make it.** All six panes have updated light and dark appearances. The gallery uses blue and teal previews, Setup illustrates your selected layout, and Outlines shows your color and opacity on two example windows. Resizing Settings now respects its 760 × 540 minimum.

**Find unassigned shortcuts and Raycast commands.** Open [Assign shortcuts](shortcuts.md) to record a first binding. Browse all 44 [Raycast command names](raycast.md#commands-to-try) without enabling the integration or running a script.

The settings file format, default shortcuts and permissions are unchanged from 0.4.1.

## 0.4.1

[Download Wahoo 0.4.1](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.4.1) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Show the direction control only for Pinwheel.** Selecting Dwindle, Tall, Wide or Centered in **Settings → Layout** hides the entire row. Select Pinwheel again and your previous [direction](configuration.md#pinwheel-direction) is still selected. Desktops with their own layout keep their settings.

## 0.4.0

[Download Wahoo 0.4.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.4.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Choose the direction of Pinwheel.** In **Settings → Layout → Pinwheel direction**, select **Mirrored** to start on the right. Window 2 opens on the left and 3 goes below it. Four windows form `2 1 / 3 4`. The [direction setting](configuration.md#pinwheel-direction) applies to every desktop using Pinwheel. Clockwise remains the default. If other Macs share your settings file, [check their versions](configuration.md#sharing-settings-between-versions) before choosing Mirrored.

**Keep larger Pinwheel layouts in place after an update.** Wahoo can now recognize a matching grid with five or more windows on relaunch, including windows you swapped and dividers you resized. It uses the current window positions without saving window titles or a history of your desktops.

## 0.3.5

[Download Wahoo 0.3.5](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.3.5) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Keep the focus outline intact around menus and floating windows.** A menu bar popup could erase more of the border than it covered. A floating window with transparent margins could make an entire corner disappear. Wahoo now lets macOS draw those windows above the outline.

Small, visible [suggestion strips](troubleshooting.md#a-popup-crosses-the-focus-outline) still get a gap. Wahoo skips hidden strips and strips known to belong to a different desktop. The drag target retains its full outline. Your settings, shortcuts and permissions stay the same.

## 0.3.4

[Download Wahoo 0.3.4](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.3.4) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**An oversized window can share the desktop again.** When an app kept a size larger than the usable desktop, Wahoo could mistake that size for a minimum. The next window could land on top of it. All five layouts now ignore impossible measurements and give the window another chance to resize when it becomes visible or moves to a different desktop.

Your shortcuts, rules and layout preferences stay the same. [If a tile is still the wrong size](troubleshooting.md#a-tile-is-the-wrong-size), check whether the app has a minimum size of its own.

## 0.3.3

[Download Wahoo 0.3.3](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.3.3) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Reopened windows join the layout sooner.** Some apps show a window before macOS can describe it to Wahoo. A window that stayed in the same place could wait several seconds for another check. Wahoo now checks again in short intervals and stops the extra checks when the window is ready or the retry period ends.

Your shortcuts, window rules and configuration stay the same. [Try it with two empty windows](trying-wahoo.md) or [report a persistent delay](troubleshooting.md#an-app-takes-a-moment-to-tile-after-reopening).

## 0.3.2

[Download Wahoo 0.3.2](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.3.2) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**The focus outline leaves room for popups.** A translucent suggestion panel could show the focus border across its text. Wahoo now clears the part of the border covered by a popup and redraws it when the popup closes. The rest of the outline stays visible, and drag targets still get the full ring.

This works with tiled and floating windows. Wahoo uses [window positions and stacking order](trust.md#what-wahoo-can-see-and-change) when macOS reports a separate popup window. The change is automatic and keeps your outline color, opacity, shortcuts and window rules.

## 0.3.1

[Download Wahoo 0.3.1](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.3.1) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Switching tabs keeps your split in place.** Earlier versions could mistake a tab titled “Account Settings” or a file named `Preferences.json` for a settings panel. Wahoo would float that window and expand its neighbor underneath it.

Wahoo now matches [specific panel titles](configuration.md#window-rules) and skips that check for recognized browsers, even for a tab called “Settings”. Saved rules and temporary float choices still take priority. This patch uses the same config format and shortcuts as 0.3.0.

## 0.3.0

[Download Wahoo 0.3.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.3.0) or quit Wahoo, run `brew upgrade --cask vheissulabs/tap/wahoo` and reopen it.

**Fib is now Pinwheel.** The same clockwise layout fills the four corners and repeats inside each one. Existing [dotfiles](configuration.md#sharing-settings-between-versions), `--fib` launches and `layout.fib` commands still work. In Raycast, look for **Use Pinwheel Layout**.

**Three layouts keep a primary window in view.** Try Tall for a full-height editor, Wide for a full-width browser or Centered for a workspace with tools on both sides. Compare all five layouts with the 1–10 window slider in **Settings → Layout**. Choose **Desktops…** to try one on a single desktop.

- **Adjust panes…** changes the [size and position](configuration.md#primary-panes) for every desktop using that layout. The same settings live in `primaryPanes` in your dotfile.
- **Arrange window → Make primary** exchanges the focused tile with the primary. **Undo layout change** reverses it.
- [Assign a shortcut](shortcuts.md#choose-a-layout-or-a-primary-window) or use [Raycast](raycast.md) to make a tile primary or switch the default layout. Existing key bindings stay in place.

**Syncing settings across Macs?** Wahoo reads files from 0.2.0 unchanged. Saving a change writes `"Pinwheel"` in place of `"Fib"`. Upgrade the other Macs before syncing the new name, pane settings or shortcut IDs. [How to share settings between versions](configuration.md#sharing-settings-between-versions)

## 0.2.0

[Download Wahoo 0.2.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.2.0) or upgrade with `brew upgrade --cask vheissulabs/tap/wahoo`. Open Wahoo again after upgrading. Your existing settings work as they are.

### Try one change at a time

To compare layouts without moving anything, slide **Settings → Layout → Preview** from 1 to 10 windows. To give one side of the screen more room, select **Spacing → Screen edges → Per edge**. Set [each edge in points or pixels](configuration.md#screen-edge-padding) while keeping the gap between tiles.

1. Start with **Settings → Setup** to check Accessibility, the desktop keys macOS has enabled and any shortcut conflicts. Your existing bindings stay in place unless you edit them or apply a [preset](shortcuts.md#start-from-a-preset).
2. If you like Fib for most things but want Dwindle on a coding desktop, open **Layout → Desktops…**. Choose Dwindle for just that [desktop number](configuration.md#a-different-layout-on-one-desktop).
3. Try **Arrange window → Maximize tile** while reading a long document. Choose **Restore tile** to recover your split, or focus another tile. You can also resize or undo the last layout edit. These [new actions](shortcuts.md#resize-maximize-or-undo) leave your keyboard free until you assign keys.
4. With an external monitor connected, choose **Move focused window to → Other display**. Wahoo [moves the window](shortcuts.md#move-between-displays) to the desktop already open there and retiles both sides.

### When a layout looks wrong

- Fullscreen apps no longer take a desktop number. With a fullscreen app between desktops 2 and 3, **⌘3** still goes to Desktop 3. **⇧⌘3**, Raycast, the menu and saved desktop layouts use that same numbering.
- If a visible tile stays blocked by missing window details, **Check layout** names the affected desktop and app when available. Wahoo retries automatically. [See the warning](troubleshooting.md#a-tile-is-the-wrong-size)
- Wahoo checks more title-bar positions before a move and accounts for apps that enforce a minimum size against a screen edge.
- A second copy of Wahoo checks for an existing manager before it starts tiling. Window operations also check whether the Mac is locked.
- **General → Diagnostics → View Summary** prepares a short [support summary](troubleshooting.md#inspect-the-running-setup). You decide what to copy and where to share it.

### Before sharing settings

Open **General → Updates** for instructions specific to your installation. Use **General → Configuration** to [export a backup, review an import or reset the file](configuration.md#import-export-and-reset). If you sync dotfiles with a Mac running 0.1.1, check the [version notes](configuration.md#sharing-settings-between-versions) before adding new keys. The [compatibility guide](compatibility.md) lists the checks run on each platform.

### Release checks

The build checks all compiled components for Apple silicon and Intel support without starting them. See [App Update Required](troubleshooting.md#macos-says-app-update-required) if macOS warns about a component after testing.

## 0.1.1

An invisible panel could leave the last window stuck at half width. Wahoo can now identify a hidden panel when it can read another visible window from the same app on that desktop. A visible window with missing details still protects its layout.

The orange warning in Settings now opens an explanation and recovery actions for Accessibility or configuration problems. The app includes the MIT license and a [guide to permissions and data](https://github.com/VheissuLabs/Wahoo/blob/v0.1.1/docs/trust.md).

[Get 0.1.1](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.1.1) · [Read the 0.1.1 guide](https://github.com/VheissuLabs/Wahoo/tree/v0.1.1#readme)

## 0.1.0

The [first release](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.1.0) introduced native desktop moves, Fib and Dwindle tiling, floating rules, drag and drop, configurable shortcuts, JSON settings and optional Raycast commands.

[Back to Wahoo](../README.md)
