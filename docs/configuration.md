# Take Wahoo with you

Wahoo keeps portable settings and rules in one file, **`~/.config/wahoo/config.json`**. Open **Settings → General → Show File** to find the exact file this copy uses. If the running app has an absolute `XDG_CONFIG_HOME`, Wahoo uses `$XDG_CONFIG_HOME/wahoo/config.json`. A shell setting may only apply to apps started from that shell.

**Try a live edit.** In Wahoo 0.5.0 or later, press **⌘F** in Settings, search for `outlineOpacity` and press **Return** to reveal the slider and preview. Keep Settings open, change `outlineOpacity` to `65` in your editor and save. The slider in **Appearance → Outlines** should move within a moment. Move it again in Wahoo and check the file. Both directions work without restarting.

[All defaults](config.example.json) · [Shortcut editor](shortcuts.md) · [Action IDs](reference.md) · [Raycast](raycast.md)

## Import, export and reset

Open **General → Configuration**. To try someone else's dotfile, export yours first. You can import that copy to go back.

- **Export…** writes a complete JSON copy of the last saved settings and window rules. Pick a separate file. The copy can contain private names from title and wildcard rules. A temporary command-line layout override stays out of it.
- **Import…** validates the selected JSON and shows a summary before applying it. Check login startup, Dock refresh, Workspace Memory and local Raycast access. Selecting **Import Settings** replaces the whole configuration. For compatibility, files that omit desktop bindings keep the [original Command shortcuts](#desktop-shortcuts).
- **Reset…** previews the defaults. **Reset Settings** clears saved rules, shortcuts and appearance changes, turns off login startup, Workspace Memory and Raycast commands, and restores the default display behavior. Saved arrangements stay on this Mac until you choose **Forget…**.

**Cancel** leaves everything as it was. Import and reset write through the active file’s symlink. Wahoo refuses the change if the target or its contents change during review. If a file error is showing, repair the active file and reload it before replacing it.

## Desktop shortcuts

A new installation of Wahoo 0.8.1 or later writes the desktop shortcuts explicitly. **Control–number** belongs to Mission Control and **Control–Shift–number** moves a window and follows it. Turn on the matching **Switch to Desktop** keys under **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**.

Existing files retain the behavior of version 1 of the file format. If a file omits `disabledKeys`, every assigned shortcut is enabled. If it omits a primary move binding, that move uses Shift–Command–number. This also applies to a file containing only `{}`. Wahoo leaves an existing file alone when it opens.

To switch just these keys, merge the following entries into your config. Keep other disabled IDs, custom bindings and second slots you still use. Remove any `move.N` entries from `disabledKeys` for the moves you want to enable. Check for other uses of these combinations first.

```json
{
  "disabledKeys": [
    "desktop.1", "desktop.2", "desktop.3", "desktop.4", "desktop.5",
    "desktop.6", "desktop.7", "desktop.8", "desktop.9"
  ],
  "shortcuts": {
    "move.1": "ctrl+shift+1",
    "move.2": "ctrl+shift+2",
    "move.3": "ctrl+shift+3",
    "move.4": "ctrl+shift+4",
    "move.5": "ctrl+shift+5",
    "move.6": "ctrl+shift+6",
    "move.7": "ctrl+shift+7",
    "move.8": "ctrl+shift+8",
    "move.9": "ctrl+shift+9"
  }
}
```

The same settings work in Wahoo 0.8.0. Keep `ctrl+1` through `ctrl+9` out of Wahoo’s `shortcuts` object. The recorder and config validator reserve them for Mission Control. The [Classic preset](shortcuts.md#start-from-a-preset) uses the original Command keys.

## Two shortcuts in a dotfile

On Wahoo 0.6.0 and later, add a second key to an action by giving its [secondary ID](reference.md) a combination. For example, this adds Control–Option–Shift–Left Arrow alongside the built-in Control–Option–Shift–H. Both put the focused tile in the bottom left of a three-window Pinwheel layout.

```json
{
  "shortcuts": {
    "second.stack.left": "ctrl+option+shift+left"
  }
}
```

Merge the entry into your existing `shortcuts` object. To release one combination while keeping its assignment, include just that ID in `disabledKeys`. Removing an override restores that slot’s default. Most secondary slots start empty.

**Focus keeps its original IDs.** For example, `focus.left` and `arrow.left` control the two shortcuts for focusing left. Existing remaps and disabled arrows carry over. Other secondary IDs use `second.` followed by the primary ID. The two slots for opening Settings are `settings` and `second.settings`.

The sidebar width stays in local macOS preferences alongside the window frame. Dragging the divider leaves your dotfile and exported settings unchanged.

## Workspace Memory

In Wahoo 0.8.0 or later, **General → Remember window arrangements** asks what to do when a window opens elsewhere. Only that choice goes in portable settings and exports. Set `workspaceMemory` to one of the following values.

| Value | Behavior |
| --- | --- |
| `"off"` | Default. Leave existing arrangements on disk and stop learning or restoring. Wahoo omits the key when saving. |
| `"stay"` | Remember matching tile groups and floating positions within the desktop and display where the window opens. |
| `"restore"` | Also try to return an unambiguous single window to its saved desktop or display without switching your view. |
| `"follow"` | **Return and follow** in 0.8.3 or later. Switch to the saved desktop only if the window has focus when the move starts. Background windows return quietly. [Set up the matching Mission Control shortcut](workspace-memory.md#try-return-and-follow). |

For example, to remember layouts while keeping windows where they open, add this setting.

```json
{
  "workspaceMemory": "stay"
}
```

Setting a mode in the file or importing it supplies the choice directly. Each Mac learns its own arrangements. To clear them, choose **General → Workspace Memory → Forget…**. [Try a 60/40 split](workspace-memory.md#try-a-6040-split) · [What Wahoo stores](trust.md#what-stays-on-disk)

## Sharing settings between versions

**Sharing with Wahoo 0.8.0 through 0.8.2?** These versions reject `"follow"`. Choose `"restore"` for quiet returns or `"stay"` to keep windows where they open until every Mac sharing the file runs 0.8.3 or later. Upgrades preserve your choice.

**Sharing with Wahoo 0.7.0 or earlier?** Leave out `workspaceMemory` until every Mac sharing the file runs 0.8.0 or later. Older builds reject the new key even if you set it to `"off"`.

**Sharing with Wahoo 0.6.0 or earlier?** Older builds reject `spacingEnabled` and `spacingMode`. Turning **Spacing** on and selecting **Custom** omits both fields on save. For zero gaps on those builds, set `gap` and `padding` to `0` and remove `edgePadding`.

**Still using 0.5.0 or earlier on another Mac?** Keep `settings` and IDs starting with `second.` out of `shortcuts` and `disabledKeys` in the shared file until every Mac supports them. Older versions reject unknown IDs. You can keep using `focus.*` and `arrow.*`.

**Using Wahoo 0.3.5 or earlier on another Mac?** Leave out [`pinwheelDirection`](#pinwheel-direction) until every Mac sharing the file runs 0.4.0 or later. Selecting **Clockwise** in Settings removes the field on save.

Wahoo 0.10.0 and later accept `"Scroll"` for `layout` and entries in `desktopLayouts`. Its shortcut ID is `layout.scroll`. Use `"scrollStyle": "fullWidth"` for one tile in view at a time, or omit `scrollStyle` for the default `"columns"` style. The setting applies to all [Scroll desktops](../README.md#scroll). Versions through 0.9.1 cannot read that choice. Switch back to an older layout and remove `scrollStyle`, Scroll overrides and bindings before downgrading or sharing a file with older installations.

**Pinwheel was called Fib through 0.2.0.** Wahoo 0.3.0 and later accept `"Fib"` and `"Pinwheel"` in both `layout` and `desktopLayouts`. Opening a file leaves it untouched. Saving a change or exporting a copy writes `"Pinwheel"`. If you share a file with an older Mac, use `"Fib"` in both places before syncing to that Mac.

While any Mac still runs **0.2.0**, stick to `"Fib"` and `"Dwindle"`. Omit `primaryPanes` and leave `makePrimary` and the `layout.*` action IDs out of `shortcuts` and `disabledKeys`. The older app rejects those additions. [Validate the file](#check-an-edit) with the oldest Wahoo you use.

Wahoo 0.2.0 reads the 0.1.1 configuration. Both versions use the same default file. A separate local app identifier still uses the same dotfile unless you supply another configuration directory.

If one Mac still uses 0.1.1, keep these additions out of the shared file until both copies support them.

- The `desktopLayouts` field, including an empty object.
- The `edgePadding` field. Choose **Appearance → Spacing → Screen edges → All** to remove it and use the saved `padding` value.
- The new action IDs in either `shortcuts` or `disabledKeys` — `resize.wider`, `resize.narrower`, `resize.taller`, `resize.shorter`, `toggleMaximize`, `undoLayout`, `display.previous` and `display.next`.

Before adding settings that require 0.2.0, commit the working file in your dotfiles or export a copy. To switch back, restore that version and validate it with the older app before starting it. For example, if the installed app is still 0.1.1, run

```sh
/Applications/Wahoo.app/Contents/MacOS/Wahoo --check-config ~/.config/wahoo/config.json
```

Validation leaves the file and your windows untouched. If a newer configuration has already reached the older Mac, Wahoo will flag the unfamiliar field or binding. Revert the affected edit and reload.

## Start small

A file can contain just the settings you want to change. Missing fields use the defaults for the file format, including the [original desktop keys](#desktop-shortcuts). Merge these examples into your file to keep your existing choices. The next change made in Wahoo writes the complete configuration, sorted by key.

```json
{
  "version": 1,
  "layout": "Pinwheel",
  "gap": 8,
  "padding": 12,
  "outlineColor": "#2563EB",
  "outlineOpacity": 65,
  "hideFocusWhenAlone": true
}
```

With Classic bindings, this example leaves ⌘1 to your browser, keeps the screenshot shortcut ⇧⌘5, and moves the two corner actions to a different pair of keys.

```json
{
  "disabledKeys": ["desktop.1", "move.5"],
  "shortcuts": {
    "stack.left": "ctrl+option+shift+j",
    "stack.right": "ctrl+option+shift+k"
  }
}
```

Turning off a Wahoo shortcut frees it for other apps. A disabled action keeps its chosen binding, so it comes back with the same key when enabled again. You can exchange two bindings in one save. Every action needs a unique combination, including disabled actions.

## Window spacing

In Wahoo 0.7.0 or later, open **Settings → Appearance** and turn **Spacing** off to make tiles meet each other and the edges of the usable desktop. Wahoo leaves room for the menu bar and a permanently visible Dock. With Dock auto-hide enabled, tiles use that edge even when you briefly reveal the Dock. Wahoo remembers your mode, gap and margins. Turning the switch back on restores them.

To turn spacing off from your dotfiles, add this field to your existing configuration.

```json
{
  "spacingEnabled": false
}
```

With **Spacing** on, **Custom** uses your saved `gap`, `padding` and optional `edgePadding`. Existing files start in this mode. To follow each Mac’s own setting, use **Match macOS**.

```json
{
  "spacingEnabled": true,
  "spacingMode": "macOS"
}
```

Wahoo still arranges the windows. It reads [Tiled windows have margins in Desktop & Dock](https://support.apple.com/en-gb/guide/mac-help/mchlp1119/mac) and applies the same spacing between tiles and around the desktop. Changes take effect while Wahoo runs. When system margins are off, the gap is zero. When they’re on, Wahoo uses the saved system value or 8 points if none is available.

The system value stays on that Mac. Switching modes leaves your custom numbers in the file and your macOS preferences untouched. To return to your own numbers, select **Custom** or set `"spacingMode": "custom"` with spacing enabled.

## Screen edge padding

In **Settings → Appearance → Spacing → Custom**, leave **Screen edges** on **All** for a single margin. Select **Per edge** to edit **Top**, **Right**, **Bottom** and **Left**. Type a whole number from 0 to 80 or use the small arrows. **Between windows** remains independent.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="appearance-edges-dark.png">
  <img src="appearance-edges-light.png" alt="Appearance settings with Per edge and Pixels selected and four independent margin controls" width="824">
</picture>

To leave extra room below the menu bar, try this example in 0.2.0 or later.

```json
{
  "padding": 8,
  "edgePadding": {
    "unit": "px",
    "top": 36,
    "right": 16,
    "bottom": 22,
    "left": 12
  }
}
```

All four sides are required. Use `"pt"` for points (the default if `unit` is missing) or `"px"` for display backing pixels. Changing units keeps the numbers. On a 2× display, 36 pixels occupy 18 points. Some apps round their frames to whole points. Wahoo measures from the usable desktop, taking the menu bar and Dock into account.

Saving the file updates Settings and retiles windows across desktops. To return to the saved shared margin, remove `edgePadding` or choose **All**. **Reset** in Spacing restores both the shared margin and the window gap to 8 points. The **Preview** slider only changes how many windows the gallery shows. It starts at four, accepts 1–10 and stays out of the file.

## Pinwheel direction

In **Settings → Layout**, select **Pinwheel**. The **Pinwheel direction** row appears below the previews. Starting in 0.4.1, selecting a different default layout hides that row, even if you use Pinwheel on an individual desktop.

**Clockwise** starts on the left. **Mirrored** starts on the right, then places the second window to its left. Compare the orders with the [four-window diagrams](../README.md#reverse-pinwheel).

<details>
<summary>See Mirrored in Layout settings</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="layout-mirrored-dark.png">
  <img src="layout-mirrored-light.png" alt="Mirrored selected under Pinwheel direction, with windows 2 and 1 across the top and 3 and 4 below" width="824">
</picture>

</details>

To start new Pinwheel layouts on the right in Wahoo 0.4.0 or later, add the direction to your existing file. If you use Pinwheel only on specific desktops, add just the `pinwheelDirection` field to keep your default layout.

```json
{
  "layout": "Pinwheel",
  "pinwheelDirection": "mirrored"
}
```

This choice applies to all desktops that use Pinwheel, including overrides. With three tiles, the mirrored order puts windows 2 and 3 on the left and gives 1 the right column. The [corner shortcuts](shortcuts.md#make-the-left-column-a-stack) and title-bar drops still work. Choosing a different layout leaves the direction saved for later.

Change direction while Wahoo is running to flip existing tiles. On launch, Wahoo keeps a compatible grid in place, including manual swaps and resized dividers. [Sharing settings with older versions](#sharing-settings-between-versions)

## A different layout on one desktop

In the four-tile menu, **Layout** changes just the numbered desktop shown in the menu. **Default (Pinwheel)** follows the global layout, while **Pinwheel** keeps that desktop on Pinwheel even if the default changes.

To manage all desktops, choose **Settings → Layout → Desktop Layouts** and change a desktop from **Default** to **Pinwheel**, **Dwindle**, **Tall**, **Wide**, **Centered**, **Scroll** or **Float**. The gallery, layout shortcuts and Raycast commands such as **Use Tall Layout** set the default. **Use Tall on Current Desktop** sets an override, and **Reset Current Desktop Layout** removes it. An explicit choice stays in force when you change the default. **Use Default for All** clears every override.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="desktops-dark.png">
  <img src="desktops-light.png" alt="Desktop 1 follows the default while desktops 2, 3 and 4 use Float, Pinwheel and Scroll" width="528">
</picture>

Choose **Float** to move and resize windows freely. Wahoo restores the pre-tiling frame when available. Window rules and manual tiling choices apply again when you switch back to a tiling layout. Float is available only as a desktop override. Remove Float overrides before using this file with Wahoo 0.10.6 or earlier.

For example, float windows on Desktop 2, tile Desktop 3 with Pinwheel and scroll through windows on Desktop 4.

```json
{
  "layout": "Pinwheel",
  "desktopLayouts": { "2": "Float", "3": "Pinwheel", "4": "Scroll" }
}
```

These choices follow the numbered desktops in Mission Control. Opening or closing a fullscreen app leaves the numbers alone. If you reorder ordinary desktops, the preference applies to the new occupant of that number. A saved number with no available desktop remains listed until cleared. Only the layout choice is saved. Window IDs and temporary positions stay out of the file.

Wahoo omits `desktopLayouts` when there are no overrides. If you share a config with a Mac running 0.1.1, upgrade it before adding this field. Earlier versions flag it as unknown.

## Primary panes

To keep your editor on the right while terminals stack on the left, choose **Tall**. In **Settings → Layout → Adjust panes…**, select **Right**, slide **Width** to the size you want and choose **Apply**. The previews update while you adjust the sliders. **Cancel** discards the edits. **Reset to Defaults** followed by **Apply** restores all three panes.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="panes-dark.png">
  <img src="panes-light.png" alt="Primary panes with position controls for Tall and Wide and separate size sliders for all three layouts" width="564">
</picture>

The first tiled window gets the primary pane. Focus another tile and choose **Arrange window → Make primary** to swap the two. You can also drag one onto the other. Changing focus alone keeps the arrangement intact.

| Layout | `position` | Default `percent` | Placement |
| --- | --- | --- | --- |
| `Tall` | `left` (default) or `right` | 60 | Full height, other tiles stacked beside it |
| `Wide` | `top` (default) or `bottom` | 60 | Full width, other tiles in a row |
| `Centered` | `center` | 50 | Two tiles sit side by side. With three or more, the primary sits between two stacks |

Settings apply to all desktops using that layout. This example keeps Pinwheel as the default, switches Desktop 2 to a right-hand editor, gives Desktop 3 a bottom pane and widens the middle of Desktop 4.

```json
{
  "layout": "Pinwheel",
  "desktopLayouts": { "2": "Tall", "3": "Wide", "4": "Centered" },
  "primaryPanes": {
    "Tall": { "position": "right", "percent": 62 },
    "Wide": { "position": "bottom" },
    "Centered": { "percent": 56 }
  }
}
```

Use whole percentages from 30 to 70. Wahoo applies them to the available width (Tall or Centered) or height (Wide) after padding and gaps. A single tile fills the desktop. App minimum sizes can limit the split or force another row or column. Dragging a divider adjusts that desktop without writing a new percentage to the file.

Both `position` and `percent` are optional. Omitted values use the defaults in the table. Wahoo skips `primaryPanes` when all three panes use their defaults. Changing the file while the pane editor is open updates the desktop. Reopen the editor to work from the new values.

## Put it in dotfiles

The config directory or just the file can be a symbolic link. Wahoo follows the link to save the target and watches for changes, including replacements made by an editor or Git.

If you use [GNU Stow](https://www.gnu.org/software/stow/), the package can look like this.

```text
~/dotfiles/
└── wahoo/
    └── .config/
        └── wahoo/
            └── config.json
```

For an existing regular file and a new, empty package, quit Wahoo first. The following commands keep a copy in the package and move the original aside. Check the proposed link before applying it. Skip this step if the file is already linked.

```sh
mkdir -p ~/dotfiles/wahoo/.config/wahoo
cp -ip ~/.config/wahoo/config.json ~/dotfiles/wahoo/.config/wahoo/
mv -i ~/.config/wahoo/config.json ~/.config/wahoo/config.json.before-stow
stow --simulate --verbose --dir="$HOME/dotfiles" --target="$HOME" wahoo
stow --dir="$HOME/dotfiles" --target="$HOME" wahoo
```

Reopen Wahoo and check the file. On another Mac, stow the package before starting Wahoo. You still need to allow Accessibility and set up Mission Control on each Mac.

**Review title and wildcard rules before committing.** Titles can include document names, chat names and other personal information. Wahoo writes only the titles and patterns you choose to save as rules. App rules avoid storing window titles. A shared config can also enable opening Wahoo at login, restarting the Dock on display changes, remembering workspaces and accepting local commands. Review those preferences when importing a file.

## Window rules

Use **Settings → Window Rules → Add Rule** for an app, or focus a window and choose **Always float this title** or **Always tile this title** in the Wahoo menu. This saves the exact window title for that app, including any document name. For Apple Terminal, exact rules ignore the trailing grid size (such as ` — 139×43`) so resizing keeps the same rule. Untitled windows only offer a temporary toggle. Let Wahoo fill in the app identifier. Wahoo checks exact titles first, then wildcard titles, then the app rule. Without a rule, ordinary resizable windows tile and recognized Settings and Preferences panels float.

Choose **Wildcard title** and enter a pattern like `Settings - *`. Each `*` matches zero or more characters. The whole title must match, including spaces and capitalization. Every other character is literal. Include at least one non-star character, or choose **All windows** instead. For a literal asterisk, choose **Exact title**.

If several patterns match, the one with the most non-star characters wins. Ties use the first pattern in case-sensitive string order. Each pattern applies only to the selected app.

Use `titlePattern` instead of `title` for a wildcard rule. Older builds without wildcard support reject this field. Update all Macs sharing your settings before saving patterns.

```json
{
  "rules": [
    { "app": "Rex", "key": "com.superlogical.rex", "titlePattern": "Settings - *", "placement": "float" }
  ]
}
```

Since 0.3.1, Wahoo floats a resizable settings panel by default when the whole title is `Settings`, `Preferences`, or the app name followed by either word, such as `Terminal Settings`. A filename like `Settings.swift` stays tiled. Wahoo skips this title check for apps that declare both HTTP and HTTPS support, as well as Yab and Zen. [How browser detection works](trust.md#what-wahoo-can-see-and-change)

This example floats TextEdit except for a window titled exactly `Notes.txt`.

```json
{
  "rules": [
    { "app": "TextEdit", "key": "com.apple.TextEdit", "placement": "float" },
    { "app": "TextEdit", "key": "com.apple.TextEdit", "title": "Notes.txt", "placement": "tile" }
  ]
}
```

`app` is the display name. `key` is the bundle identifier, with `name:App Name` as a fallback for apps without one. `title` is optional and case-sensitive. `placement` accepts `tile` or `float`. Each app can have one app rule and one rule per distinct title or pattern. Apps can change their window titles as you work. A fixed-size window cannot be forced to tile.

## All settings

| Field | Default | Meaning |
| --- | --- | --- |
| `version` | `1` | File format version |
| `layout` | `"Pinwheel"` | `"Pinwheel"`, `"Dwindle"`, `"Tall"`, `"Wide"` or `"Centered"` |
| `pinwheelDirection` | `"clockwise"` (omitted) | [Pinwheel direction](#pinwheel-direction), either `"clockwise"` or `"mirrored"` |
| `desktopLayouts` | Omitted | [Map of desktop numbers to layout names](#a-different-layout-on-one-desktop) |
| `primaryPanes` | Omitted | [Position and size](#primary-panes) for Tall, Wide and Centered |
| `spacingEnabled` | `true` (omitted) | Set to `false` for zero gaps and margins in either mode |
| `spacingMode` | `"custom"` (omitted) | [Window spacing](#window-spacing) uses your numbers with `"custom"` or the system value with `"macOS"` |
| `gap` | `8` | Custom space between tiles, 0–40 points |
| `padding` | `8` | Custom shared margin around the desktop, 0–40 points |
| `edgePadding` | Omitted | [Four separate margins](#screen-edge-padding), each 0–80 in `pt` or `px`. Takes precedence over `padding` |
| `drag` | `"Swap tiles"` | `"Swap tiles"`, `"Float window"` or `"Snap back"` |
| `dragToMaximize` | `false` (omitted) | [Drag to the top edge](../README.md#mouse-controls) to maximize, then drag down to restore. Requires Wahoo 0.9.0 or later. |
| `doubleClickToMaximize` | `false` (omitted) | Double-click empty title bar space to toggle maximize when macOS is set to Do Nothing. Requires Wahoo 0.9.0 or later. |
| `dragToResize` | `true` | Drag an inside edge to resize neighboring tiles |
| `showFocusOutline` | `true` | Show the [focus outline](troubleshooting.md#a-popup-crosses-the-focus-outline) around tiled and floating windows |
| `showDropOutline` | `true` | Preview a drop before letting go |
| `hideFocusWhenAlone` | `false` | Hide the focus outline with one visible window, including floaters in the count |
| `outlineColor` | `"accent"` | macOS accent or a six-digit sRGB color such as `"#2563EB"` |
| `outlineOpacity` | `100` | Shared opacity for both outlines, 0–100 percent |
| `workspaceMemory` | `"off"` (omitted) | [Workspace Memory](#workspace-memory) accepts `"off"`, `"stay"`, `"restore"` or `"follow"` |
| `refreshDock` | `true` | Restart the Dock once after an added display settles |
| `showNumber` | `false` | Show the desktop number in the menu bar for two seconds after a switch |
| `openAtLogin` | `false` | Request startup at login. macOS may require approval in Login Items |
| `raycastCommands` | `false` | Allow local action requests while Wahoo runs |
| `shortcuts` | [Nine Control–Shift moves](#desktop-shortcuts) | Overrides keyed by [primary or secondary shortcut ID](reference.md) |
| `disabledKeys` | `desktop.1` through `desktop.9` | Releases the optional Command–number bindings on fresh installs |
| `rules` | `[]` | Saved app, wildcard and exact-title overrides |

Use integers for point sizes, pixel sizes and percentages. Window positions, temporary floating decisions, the current pause state, Settings window size, shortcut conflicts and macOS permissions stay local. On first launch with no config file, Wahoo imports its earlier macOS preferences, login status and `~/Library/Application Support/Wahoo/rules.json` if present.

## Check an edit

Validate the installed config or a file you are preparing to commit. Both commands are read-only.

```sh
/Applications/Wahoo.app/Contents/MacOS/Wahoo --check-config
/Applications/Wahoo.app/Contents/MacOS/Wahoo --check-config ~/dotfiles/wahoo/.config/wahoo/config.json
```

Use strict JSON without comments or trailing commas. Wahoo checks the version, field names, types, ranges, rules and duplicate shortcuts. System-wide shortcut conflicts are checked when Wahoo registers the keys.

If a live edit fails, the last working settings remain in effect. At startup, an invalid file keeps window management idle. Read the error under **General → Configuration**, correct the file and save. **Reload** retries immediately. Wahoo also refuses to overwrite an edit it has not loaded. If a linked file disappears, restore its target before reloading.

[Back to Wahoo](../README.md)
