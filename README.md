<p align="center">
  <img src="docs/wahoo.png" alt="" width="96" height="96">
</p>

<h1 align="center">Wahoo</h1>

<p align="center">Automatic window tiling on your existing macOS Spaces.</p>

<p align="center">
  <a href="https://github.com/VheissuLabs/Wahoo/releases/download/v0.12.0/Wahoo-0.12.0.dmg"><strong>Download for Mac</strong></a>
  · <a href="https://github.com/VheissuLabs/Wahoo/releases/download/v0.12.0/Wahoo-0.12.0.zip">ZIP</a>
  · <a href="https://github.com/VheissuLabs/Wahoo/releases/latest">Release notes</a>
  · <a href="LICENSE">MIT License</a>
</p>

Wahoo lives in the menu bar. Open a window and it takes a tile. Move it to another desktop and the windows you left behind fill the space. You can still swipe between desktops, use Mission Control and leave chat apps floating. Wahoo runs on its own with System Integrity Protection enabled.

**Before you grant Accessibility access**, [see what Wahoo reads, changes and saves](docs/trust.md). Window management runs locally. Wahoo has no analytics or account requirement.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/layout-dark.png">
    <img src="docs/layout-light.png" alt="Wahoo Layout settings comparing four windows in Pinwheel, Dwindle, Scroll, Tall, Wide and Centered" width="824">
  </picture>
</p>

**[Try Wahoo in five minutes](docs/trying-wahoo.md)** · [Keyboard shortcuts](docs/shortcuts.md) · [Dotfiles](docs/configuration.md) · [Raycast](docs/raycast.md) · [All actions](docs/reference.md) · [Troubleshooting](docs/troubleshooting.md)

**[New in 0.12.0](docs/changes.md#0120)** · Right-click for Settings, see desktop layouts at a glance, and follow reopened windows sooner.

**[Fixed in 0.10.6](docs/changes.md#0106)** · The focus outline follows square and rounded window corners.

**[Fixed in 0.10.5](docs/changes.md#0105)** · Wahoo keeps tiling the active desktop when an app leaves an unreadable offscreen window behind after you close its last visible window.

[New in 0.10.0](docs/changes.md#0100) · [Scroll](#scroll) through horizontal columns or give each window the full work area.

[New in 0.9.1](docs/changes.md#091) · The focus outline hides in Mission Control and returns as your window settles.

[New in 0.9.0](docs/changes.md#090) · [Drag a tile to the top edge](#mouse-controls) to maximize it. Drag down to restore the split. Use [wildcard titles](#window-rules) to match changing window names.

[New in 0.8.4](docs/changes.md#084) · Wahoo uses less CPU to check open windows and skips redundant work while you drag.

[New in 0.8.3](docs/changes.md#083) · [Return and follow](docs/workspace-memory.md#try-return-and-follow) takes you to the saved desktop of the app you just opened. Background windows return quietly. Drag a window elsewhere to teach Wahoo its new home.

[New in 0.8.2](docs/changes.md#082) · The focus outline follows the curved edges of suggestion bars without leaving extra gaps. [How outlines work](#outlines)

[New in 0.8.1](docs/changes.md#081) · New installs leave ⌘1–9 and ⇧⌘1–9 available to your apps. [Use Mission Control for desktop switching](#shortcuts) and add Shift to move a window. Upgrades keep your current bindings.

[New in 0.8.0](docs/changes.md#080) · [Remember window arrangements](docs/workspace-memory.md) across app restarts and display changes. [Connect Raycast 2](docs/raycast.md) using its Script Folders control.

[New in 0.7.0](docs/changes.md#070) · Navigate the redesigned Settings window with Back and Forward. [Remove gaps, choose your own margins or match macOS](#preview-and-spacing).

[New in 0.6.0](docs/changes.md#060) · Give any action [two shortcuts](docs/shortcuts.md#use-two-shortcuts-for-one-action) and drag the [Settings sidebar](#find-a-setting) to the width you like.

[New in 0.3.0](docs/changes.md#030) · Tall, Wide and Centered keep your main window in a [primary pane](docs/configuration.md#primary-panes). Fib is now called Pinwheel. [Sharing a config with an older Mac?](docs/configuration.md#sharing-settings-between-versions)

## Install

Wahoo requires **macOS 26 or later** on Apple silicon and Intel. The universal download is signed with Developer ID and notarized by Apple. The release includes SHA-256 checksums. For macOS 14 and 15, use [Wahoo 0.10.0](https://github.com/VheissuLabs/Wahoo/releases/tag/v0.10.0).

### Homebrew

```sh
brew install --cask vheissulabs/tap/wahoo
```

This uses the [VheissuLabs tap](https://github.com/VheissuLabs/homebrew-tap). Use `brew upgrade --cask wahoo` for updates or `brew uninstall --cask wahoo` to remove the app. Your Wahoo configuration stays in place. **General → Updates** shows the upgrade command for recognized Homebrew installs.

### Direct download

Open the [disk image](https://github.com/VheissuLabs/Wahoo/releases/download/v0.12.0/Wahoo-0.12.0.dmg) and drag **Wahoo** to **Applications**. If you downloaded the [ZIP](https://github.com/VheissuLabs/Wahoo/releases/download/v0.12.0/Wahoo-0.12.0.zip), unzip it and move **Wahoo.app** to **Applications**.

**General → Updates → View Latest Release** opens the GitHub release in your browser. To update, quit Wahoo, replace the app in Applications and open it again.

### First launch

1. Quit any other tiling manager, then open Wahoo from Applications. On a fresh install, **Setup** opens with a checklist. You can return to it under **Settings → Setup** in the four-tile menu.
2. Allow Wahoo under **System Settings → Privacy & Security → Accessibility**. If it is missing, use **+** and select the copy in Applications. The orange **Accessibility** button in Wahoo Settings shows the exact app path. Wahoo picks up approval automatically.
3. For desktop switching and moving, open **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**. Enable **Switch to Desktop** for each desktop you use and keep the matching Control–number shortcut. Add desktops in Mission Control as needed.
4. Choose **Check Again** in Setup. It checks the ordinary desktops you have, up to Desktop 9. **Review Shortcuts** lets you resolve registration conflicts and reclaim keys used by other apps.

Wahoo leaves your desktops in their existing order. Click the four-tile icon for the Wahoo menu. Right-click it to open **Settings** or bring the existing Settings window to the front.

> **Upgrading from 0.8.0 or earlier?** Your existing config keeps its shortcuts. To switch to the new defaults, review **Settings → Shortcuts → Presets → Wahoo**. Applying a preset replaces all custom and disabled bindings. [Change only the desktop keys](docs/shortcuts.md#leave-commandnumber-free) if you want to keep the rest.

## Find a setting

Open **Settings** from Wahoo’s four-tile menu. Click the search field or press **⌘F**. Type a few words, use **↑** and **↓** to choose a match, then press **Return**. Wahoo opens the right pane and briefly outlines the result. **Escape** in the search field returns you to the same place without changing your settings.

**Go back and forward** using the toolbar arrows or **⌘[** and **⌘]**. Back closes an active search first. Wahoo keeps the list of panes you visit in memory and leaves search terms out of it.

**Resize the sidebar** by dragging the divider beside it. Wahoo remembers the width on this Mac. If you shrink the window, the sidebar makes room for the controls and returns to your preferred width when it fits. Double-click the divider to reset it.

| Try searching for | Where you land |
| --- | --- |
| `no gaps` | **Appearance → Spacing**, where you can turn off all gaps and margins |
| `edgePadding` | **Appearance → Spacing**, including point and pixel margins |
| `opacity` | **Appearance → Outlines**, with a live sample of your color and opacity |
| `bottom left` | The expanded **Stack in a lower corner** shortcut group |
| `ctrl+shift+5` | Move window and follow → Desktop 5 on a fresh install |
| `Raycast stack window at bottom left` | The exact command in **Raycast → Available Actions** |

<details>
<summary>See the two results for “bottom left”</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/search-dark.png">
  <img src="docs/search-light.png" alt="Settings search showing the Bottom left shortcut and its matching Raycast command" width="760">
</picture>

The first result opens the shortcut group. The second shows the command name in Raycast settings. Neither action moves a window.

</details>

To find an app or a saved window title, use **Filter apps or titles** in **Window Rules**. Sidebar search skips those names. [What Wahoo reads and stores](docs/trust.md)

## Shortcuts

| Default shortcut | Action |
| --- | --- |
| ⌃1–9 | Switch to an existing desktop using Mission Control |
| ⌃⇧1–9 | Move the focused window there and follow it |
| ⌥H / J / K / L or ⌥arrows | Focus left / down / up / right |
| ⌥⇧H / J / K / L | Swap tiles in that direction |
| ⌃⌥⇧H / L | Put the focused tile at the bottom left / right with three Pinwheel tiles |
| ⌥⇧Space | Toggle floating for the focused window |

Mission Control owns **Control–number**. Wahoo leaves those keys to macOS, even when tiling is paused. The **Switch desktops** group is for optional extra keys. Choose the [Classic preset](docs/shortcuts.md#start-from-a-preset) for the original Command shortcuts.

**Each action has two independent shortcut slots.** In **Settings → Shortcuts**, edit **Toggle floating** or **Open Settings** at the top of the list. Expand **Focus a window** to see how **⌥H** and **⌥←** both focus left. To give any action a second shortcut, click **+** under **Secondary**, press the keys and choose **Save**. [Keyboard guide](docs/shortcuts.md) · [Action IDs and defaults](docs/reference.md)

The pause button at the bottom of the **Settings** sidebar suspends tiling, outlines and monitor recovery, and releases the shortcuts. Choose **Resume Wahoo** in the four-tile menu to register your enabled shortcuts and retile.

**Arrange window** lets you [resize, temporarily maximize or undo a layout change](docs/shortcuts.md#resize-maximize-or-undo) on the focused desktop. These actions also work through Raycast. Assign keys in Shortcuts if you want them.

## Layout and mouse

**Pinwheel** is the default. It fills the corners clockwise, then repeats the pattern inside each corner. With the default direction, window 3 goes below window 2, then window 4 goes below window 1.

    ┌───────────┐   ┌─────┬─────┐   ┌─────┬─────┐   ┌─────┬─────┐
    │           │   │     │     │   │     │  2  │   │  1  │  2  │
    │     1     │   │  1  │  2  │   │  1  ├─────┤   ├─────┼─────┤
    │           │   │     │     │   │     │  3  │   │  4  │  3  │
    └───────────┘   └─────┴─────┘   └─────┴─────┘   └─────┴─────┘

Window 5 appears beside 1 in the top left. Windows 6, 7 and 8 do the same in the other corners. Window 9 goes below 5, just as 3 went below 2.

### Reverse Pinwheel

In **Settings → Layout**, select **Pinwheel** and choose **Mirrored** under **Pinwheel direction**. Window 1 starts on the right. Window 2 takes the left column, and 3 goes below it. Window 4 fills the bottom right. The same left-right reflection repeats inside every corner.

    Clockwise (default)          Mirrored
    ┌─────┬─────┐               ┌─────┬─────┐
    │  1  │  2  │               │  2  │  1  │
    ├─────┼─────┤               ├─────┼─────┤
    │  4  │  3  │               │  3  │  4  │
    └─────┴─────┘               └─────┴─────┘

Changing direction flips existing Pinwheel tiles left to right on every desktop that uses it. Floating windows stay put. [Set it in your dotfiles](docs/configuration.md#pinwheel-direction) or switch back to **Clockwise** at any time.

### Dwindle

**Dwindle** splits the focused tile along its longer edge when possible. Each desktop keeps its own order and splits. Wahoo picks up compatible arrangements on launch.

### Scroll

Choose **Settings → Layout → Scroll**. Use **⌥← / ⌥→** to move through the windows on your desktop and **⌥⇧H / ⌥⇧L** to reorder them. Each desktop has its own order. Under **Scroll style**, choose how those windows share the screen.

- **Columns** starts each new column at half width. A single tile fills the desktop. Use **Arrange window → Make tile wider** or **Make tile narrower** to step through one third, half, two thirds and full width. Wahoo leaves a narrow edge of parked windows visible to accommodate macOS placement limits. Columns uses Dwindle while multiple displays are connected.
- **Full Width** gives all tiled windows the same work area. Moving focus brings one window to the front without creating a macOS fullscreen Space. This works independently on each display. Switching back to Columns restores your column widths.

The style applies to every desktop using Scroll. Both styles respect screen padding and floating rules. Horizontal trackpad gestures still go to the focused app.

### Keep one window in the same place

Choose a layout with a primary pane when you want to keep an editor, browser or video in view as other windows open. The first tile takes the primary pane. Switching focus leaves it there.

| Layout | Where the primary starts | Where the other windows go |
| --- | --- | --- |
| **Tall** | Left, 60% of the width | Stacked on the right |
| **Wide** | Top, 60% of the height | Side by side below |
| **Centered** | Middle, 50% of the width | Alternating left and right, starting on the left |

Open **Settings → Layout → Adjust panes…** to [change the size or side](docs/configuration.md#primary-panes). With two windows, Centered uses a side-by-side split until the third arrives. To put a different tile in the primary pane, focus it and choose **Arrange window → Make primary** or drag it onto the current primary.

Open the four-tile menu and expand **Layout** to change the current desktop. The menu shows the active layout beside the label. **Float** leaves windows free to move, **Pinwheel** tiles them automatically and **Scroll** arranges them in a strip. Choose **Default** to follow the global layout again.

Set the global layout in **Settings → Layout**. Use **Desktop Layouts** below the gallery to [review or change every desktop](docs/configuration.md#a-different-layout-on-one-desktop).

### Preview and spacing

Move the **Preview** slider in **Settings → Layout** to compare all six layouts with 1–10 windows. It starts at four and changes only the illustrations. Click a preview to set your default, or [assign a shortcut](docs/shortcuts.md#choose-a-layout-or-a-primary-window).

Turn **Spacing** off to remove both the gaps between tiles and the margins around the desktop. Turn it back on to restore your last [spacing mode](docs/configuration.md#window-spacing).

- **Custom** starts with an 8-point gap and an 8-point margin. Adjust **Between windows** and **Screen edges** separately. Choose **Per edge** to set [each side](docs/configuration.md#screen-edge-padding) in points or pixels.
- **Match macOS** follows **System Settings → Desktop & Dock → Tiled windows have margins**. Wahoo shows the current value and keeps your custom numbers for later.

### Change the three-window split

With the default clockwise order, focus window 3 and press **Control–Option–Shift–H** to give window 2 the entire right column. **Control–Option–Shift–L** puts window 3 back on the right.

    ┌─────┬─────┐        ┌─────┬─────┐
    │     │  2  │        │  1  │     │
    │  1  ├─────┤   →    ├─────┤  2  │
    │     │  3  │        │  3  │     │
    └─────┴─────┘        └─────┴─────┘

### Outlines

The outline follows the focused window, including floating windows. Wahoo matches the corner radius reported by macOS. If the corners differ or the radius is unavailable, Wahoo uses its usual rounded outline. At a screen edge, Wahoo draws the ring above the window shadow to keep the color even. It leaves room for [suggestions and popups](docs/troubleshooting.md#a-popup-crosses-the-focus-outline). During a drag the outline marks the drop target. Release to return to the focused window. Pausing Wahoo hides both indicators.

Under **Settings → Appearance → Outlines**, switch **Focused window** and **Drop target** on or off independently. Click the swatch to choose a shared color and use **Opacity** to adjust both outlines from 0% to 100%. The sample draws two example windows so you can see the result while Settings is in front. **Reset Color** restores the macOS accent color.

During Mission Control, Wahoo pauses tiling and hides the outline. If the same window stays focused, its outline can return as soon as the window reaches its original position and size.

Turn on **Hide when alone** to suppress the focus outline on a desktop with just one visible window. Both floating and tiled windows count. The drop target remains available.

### Mouse controls

Under **Settings → General → Mouse**, turn on **Drag to the top edge to maximize**. With two or more tiles, drag a title bar to the very top of the same display. Release when the outline fills the work area. Drag the maximized tile down and release to restore its original split. You can also use **Maximize or restore** from [Shortcuts](docs/shortcuts.md#resize-maximize-or-undo). Hold Option to use the usual alternate drag action.

**Double-click a title bar to maximize or restore** is a separate option. Set the title bar double-click action to **Do Nothing** in **System Settings → Desktop & Dock** first. Double-click an empty part of a standard title bar. Custom tab strips and controls keep their own actions. If macOS takes over your top-edge drag, check the menu bar tiling option in Desktop & Dock. Wahoo leaves system settings alone.

Both options start off. Wahoo 0.8.4 and earlier reject the new configuration keys, so upgrade any Macs sharing your settings before enabling them.

- Drag a tile by its title bar and release over the center of another tile to swap them. Drop over a gap to return the window to its slot.
- With **Swap tiles**, drag the title bar onto another display and release there. Wahoo can move the tile even if most of the window is still on the first display.
- With **three Pinwheel tiles**, drag either stacked window to the **top or bottom third of the tall window**. Release when the outline covers the slot you want. For example, drag window 3 to the lower third of window 1 to put 3 below 1 and give window 2 the entire right column. Drag it back to the lower third of 2 to reverse the move. A fourth window fills the open corner.
- Hold **Option** as you drop a tile to float it at that position. An ordinary drag moves a floating window freely.
- To snap a floating window back, **Option-drag its title bar to the left or right screen edge**. Release while the outline marks your preferred slot. For stacked tiles, move up or down along the edge to pick a slot. Let go of Option before dropping to keep the window floating. You can also press **⌥⇧Space**. These actions affect only that window and leave saved app rules intact.
- Drag an inside edge to resize adjacent tiles together. You can change the drag behavior or turn off divider resizing under **General → Mouse**.

## Window rules

Choose **Always float this title** or **Always tile this title** in the Wahoo menu. One click saves the exact title for the focused app and applies it to matching windows now and when they reopen. For Apple Terminal, exact rules ignore the trailing grid size (such as ` — 139×43`) so resizing keeps the same rule. Remove the rule under **Settings → Window Rules** to return to the previous behavior.

Use **⌥⇧Space** for a temporary change. For an untitled window the menu also offers a temporary change. Exact titles take priority over wildcard titles, then app rules.

To match changing titles, choose **Settings → Window Rules → Add Rule**, select an app, then choose **Wildcard title**. Use `Settings - *` for a family of settings panes, `*.pdf` for PDF filenames, or `*Preview*` for titles containing Preview. Choose **Float** or **Tile** and save. [Matching details and configuration](docs/configuration.md#window-rules)

Rex Settings floats by default across pane changes, including General, Server and Terminal. The Rex client stays tiled unless you override it.

Ordinary resizable windows tile by default, including Finder and chat windows. To keep an app floating, choose **Window Rules → Add Rule**, select the app and choose **Float**. Fixed-size windows, sheets and native fullscreen windows stay outside the tiled layout.

## Workspace Memory

Like your editor on the left, your terminal on the right and a 60/40 split? Turn on **Settings → General → Remember window arrangements**. Close one app and the other takes the whole desktop. Reopen it and Wahoo can put the pair back together, even if the apps started in the opposite order.

Choose **Return and follow** to switch to the saved desktop when the reopened window has focus. If you switch to another app first, the window goes back quietly. Choose **Return when safe** to keep your current desktop in view every time, or **Keep it there** to leave windows where they open.

Wahoo keeps separate arrangements for each display setup, including floating window positions. It skips ambiguous matches. Memory starts off and stores arrangements locally, outside your dotfiles. [How Workspace Memory works](docs/workspace-memory.md)

## Settings in your dotfiles

**Upgrading from 0.2.0?** Wahoo reads your existing `"Fib"` settings. Saving changes writes `"Pinwheel"`. Check the [dotfile compatibility guide](docs/configuration.md#sharing-settings-between-versions) before syncing to an older Mac.

Wahoo saves layouts, appearance, shortcuts, app rules and other preferences in **`~/.config/wahoo/config.json`**. Click **General → Show File** to reveal it. Save a valid edit and Wahoo reloads it automatically. Settings changes write back through symlinks, including GNU Stow links. If a live edit is invalid, Wahoo keeps the last working settings and shows the problem in General.

```json
{
  "layout": "Pinwheel",
  "hideFocusWhenAlone": true,
  "outlineOpacity": 70,
  "shortcuts": { "stack.left": "ctrl+option+shift+j" }
}
```

**General → Configuration** also offers [import, export and reset](docs/configuration.md#import-export-and-reset). Review saved window titles before sharing a dotfile. [Configuration guide and Stow setup](docs/configuration.md) · [Complete default file](docs/config.example.json)

## Raycast

Turn on **Settings → Raycast → Enable Raycast commands** and click **Copy Folder Path**. In Raycast 2, open **Settings → Script Commands**, turn on the upper-right switch and click **+** beside **Script Folders**. Press **⇧⌘G**, paste the path and choose the folder. Run **Open Wahoo Settings** in Raycast to check the connection. Try **Use Scroll on Current Desktop**, **Always Float This Title** or **Toggle Pause**. Run **Reload Script Commands** in Raycast after upgrading if new commands are missing. To use Raycast hotkeys, switch off the matching Wahoo shortcuts. [Connect Raycast](docs/raycast.md)

## General and native Spaces

**General** includes optional login startup and a temporary desktop number beside the icon. **Refresh the Dock when a display connects** is on by default. It restarts the Dock once after an added display settles to restore desktop shortcuts. Turn it off to keep the Dock running. Wahoo still remaps screens and retiles after display changes.

**Move to → Other display** sends a resizable window to the ordinary desktop already open on your second screen. With three or more screens, choose **Previous display** or **Next display**. Wahoo retiles the two desktops and keeps floating windows floating. [Display controls and shortcuts](docs/shortcuts.md#move-between-displays)

For an app with a single ordinary window, Wahoo briefly assigns the process to the destination Space and immediately releases the assignment. With multiple windows it uses a title-bar drag while switching desktops, then restores the pointer. Custom title bars and covered controls can prevent the gesture. Wahoo checks that the window arrived and reflows the desktop it left, even while that desktop is inactive.

Native fullscreen, windows on multiple Spaces, Dock-assigned apps and moves between displays are excluded from move-and-follow. Missing Accessibility information, app size constraints and cached Mission Control previews can delay or limit a layout. Wahoo uses private SkyLight and Accessibility interfaces that may change with macOS.

## Building and testing

Build from this directory with Xcode and its command-line tools. The optional local `.signing-identity` file selects a signing certificate by fingerprint and stays out of Git. Without it, `make` signs ad hoc. To use a different bundle identifier for local development, put it in the ignored file `.local-bundle-id`. Changing the identifier or signing identity can require fresh Accessibility approval. Quit and reopen Wahoo to load a new build.

    make
    make test test-actions
    make test-settings-live
    make test-primary
    make test-live
    make test-tiler
    make test-memory-live

`make test` also validates the guide’s JSON examples and the generated references. After changing action names, key bindings or settings defaults, run `make reference` and update the matching guide in the same change.

The tests cover layout geometry, focus changes, drop previews, mouse drops, shortcut ownership, placement rules, preference persistence, menu timing, display changes and rendering Settings. The interactive Settings test uses a hidden window and an in-memory model. The [live tests](CONTRIBUTING.md#optional-live-checks) use disposable windows and leave the active desktop in place. `test-primary` needs one visible ordinary desktop. `test-live`, `test-tiler` and `test-memory-live` need two ordinary desktops on the main display.

Only one copy manages windows at a time, even when a development build uses a different identifier. Quit the running copy from the four-tile menu before trying another. The diagnostic commands remain available while Wahoo runs.

For read-only diagnostics, run

    Wahoo.app/Contents/MacOS/Wahoo --check-config docs/config.example.json
    Wahoo.app/Contents/MacOS/Wahoo --list-actions
    Wahoo.app/Contents/MacOS/Wahoo --doctor
    Wahoo.app/Contents/MacOS/Wahoo --preview
    Wahoo.app/Contents/MacOS/Wahoo --preview --tall
    Wahoo.app/Contents/MacOS/Wahoo --check-menu
    open -g -n -W Wahoo.app --args --verify-native

The preview compares proposed and actual frames without moving windows. The last command checks the signed app's own permissions. Diagnostics go to `~/Library/Logs/Wahoo.log`. Use `--pinwheel`, `--dwindle`, `--tall`, `--wide`, `--centered` or `--scroll` to override the default and per-desktop layouts for a preview or a single launch. The older flags `--fib` and `--tile` still select Pinwheel and Dwindle respectively.

## Feedback

[Troubleshoot a move, shortcut or layout](docs/troubleshooting.md) or [report an issue](https://github.com/VheissuLabs/Wahoo/issues/new/choose) with your macOS version, display arrangement, Wahoo layout and the steps that reproduce the problem. Remove private window titles and paths from any diagnostics you choose to share.

Want to help? [Try the five-minute compatibility check](docs/compatibility.md) or [build and contribute a change](CONTRIBUTING.md).

Maintainers can follow the [release guide](docs/releasing.md) to sign, package and verify a universal build.

## License

Copyright (c) 2026 VheissuLabs. Wahoo is available under the [MIT License](LICENSE). You can use, modify and redistribute it, including commercially. Keep the copyright and permission notices with copies or substantial portions of Wahoo. The app includes the full text in `Contents/Resources/LICENSE`.
