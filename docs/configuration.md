# Take Wahoo with you

Wahoo reads and writes one file, **`~/.config/wahoo/config.json`**. Open **Settings → General → Show File** to find the exact file this copy uses. If the running app has an absolute `XDG_CONFIG_HOME`, Wahoo uses `$XDG_CONFIG_HOME/wahoo/config.json`. A shell setting may only apply to apps started from that shell.

**Try a live edit.** Keep Settings open, change `outlineOpacity` to `65` in your editor and save. The slider in **Layout → Outlines** should move within a moment. Move it again in Wahoo and check the file. Both directions work without restarting.

[All defaults](config.example.json) · [Shortcut editor](shortcuts.md) · [Action IDs](reference.md) · [Raycast](raycast.md)

## Import, export and reset

Open **General → Configuration**. To try someone else's dotfile, export yours first. You can import that copy to go back.

- **Export…** writes a complete JSON copy of the last saved settings and window rules. Pick a separate file. The copy can contain private names from exact-title rules. A temporary command-line layout override stays out of it.
- **Import…** validates the selected JSON and shows a summary before applying it. Check login startup, Dock refresh and local Raycast access. Selecting **Import Settings** replaces the whole configuration. Omitted fields take their defaults.
- **Reset…** previews the defaults. **Reset Settings** clears saved rules, shortcuts and appearance changes, turns off login startup and Raycast commands, and restores the default display behavior.

**Cancel** leaves everything as it was. Import and reset write through the active file’s symlink. Wahoo refuses the change if the target or its contents change during review. If a file error is showing, repair the active file and reload it before replacing it.

## Sharing settings between versions

Wahoo 0.2.0 reads the 0.1.1 configuration. Both versions use the same default file. A separate local app identifier still uses the same dotfile unless you supply another configuration directory.

If one Mac still uses 0.1.1, keep these additions out of the shared file until both copies support them.

- The `desktopLayouts` field, including an empty object.
- The `edgePadding` field. Choose **Layout → Screen edges → All** to remove it and use the saved `padding` value.
- The new action IDs in either `shortcuts` or `disabledKeys` — `resize.wider`, `resize.narrower`, `resize.taller`, `resize.shorter`, `toggleMaximize`, `undoLayout`, `display.previous` and `display.next`.

Before adding settings that require 0.2.0, commit the working file in your dotfiles or export a copy. To switch back, restore that version and validate it with the older app before starting it. For example, if the installed app is still 0.1.1, run

```sh
/Applications/Wahoo.app/Contents/MacOS/Wahoo --check-config ~/.config/wahoo/config.json
```

Validation leaves the file and your windows untouched. If a newer configuration has already reached the older Mac, Wahoo will flag the unfamiliar field or binding. Revert the affected edit and reload.

## Start small

A file can contain just the settings you want to change. Missing fields use the defaults. Merge these examples into your file if you want to keep your existing choices. The next change made in Wahoo writes the complete configuration, sorted by key.

```json
{
  "version": 1,
  "layout": "Fib",
  "gap": 8,
  "padding": 12,
  "outlineColor": "#2563EB",
  "outlineOpacity": 65,
  "hideFocusWhenAlone": true
}
```

To leave ⌘1 to your browser, keep the screenshot shortcut ⇧⌘5, and move the two corner actions to a different pair of keys, use their stable IDs.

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

## Screen edge padding

In **Settings → Layout → Spacing**, leave **Screen edges** on **All** for a single margin. Select **Per edge** to edit **Top**, **Right**, **Bottom** and **Left**. Type a whole number from 0 to 80 or use the small arrows. **Between windows** remains independent.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="layout-edges-dark.png">
  <img src="layout-edges-light.png" alt="Layout settings with Per edge and Pixels selected and four independent margin controls" width="824">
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

Saving the file updates Settings and retiles windows across desktops. To return to the saved shared margin, remove `edgePadding` or choose **All**. **Reset** in Spacing restores both the shared margin and the window gap to 8 points. The **Preview** slider only changes how many windows the two illustrations show. It starts at four, accepts 1–10 and stays out of the file.

## A different layout on one desktop

Choose **Layout → Desktops…** and change a desktop from **Default** to **Fib** or **Dwindle**. The normal Layout cards, menu layout choices and Raycast layout commands set the default. An explicit choice stays in force when you change the default. **Use Default for All** clears every override.

For example, keep Fib everywhere except Desktop 3.

```json
{
  "layout": "Fib",
  "desktopLayouts": { "3": "Dwindle" }
}
```

These choices follow the numbered desktops in Mission Control. Opening or closing a fullscreen app leaves the numbers alone. If you reorder ordinary desktops, the preference applies to the new occupant of that number. A saved number with no available desktop remains listed until cleared. Only the layout choice is saved. Window IDs and temporary positions stay out of the file.

Wahoo omits `desktopLayouts` when there are no overrides. If you share a config with a Mac running 0.1.1, upgrade it before adding this field. Earlier versions flag it as unknown.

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

**Review exact-title rules before committing.** Titles can include document names, chat names and other personal information. Wahoo writes only the exact titles you choose to save as rules. App rules avoid storing window titles. A shared config can also enable opening Wahoo at login, restarting the Dock on display changes and accepting local commands. Review those preferences when importing a file.

## Window rules

Use **Settings → Window Rules → Add Rule** for an app, or focus a window and open the Wahoo menu to save a rule for its current title. Let Wahoo fill in the app identifier. A title match wins over an app rule, which wins over the built-in defaults.

This example floats TextEdit except for a window titled exactly `Notes.txt`.

```json
{
  "rules": [
    { "app": "TextEdit", "key": "com.apple.TextEdit", "placement": "float" },
    { "app": "TextEdit", "key": "com.apple.TextEdit", "title": "Notes.txt", "placement": "tile" }
  ]
}
```

`app` is the display name. `key` is the bundle identifier, with `name:App Name` as a fallback for apps without one. `title` is optional and case-sensitive. `placement` accepts `tile` or `float`. Each app can have one app rule and one rule per distinct title. Apps can change their window titles as you work. A fixed-size window cannot be forced to tile.

## All settings

| Field | Default | Meaning |
| --- | --- | --- |
| `version` | `1` | File format version |
| `layout` | `"Fib"` | `"Fib"` or `"Dwindle"` |
| `desktopLayouts` | Omitted | Optional map of desktop numbers to `"Fib"` or `"Dwindle"` |
| `gap` | `8` | Space between tiles, 0–40 points |
| `padding` | `8` | Shared margin around the desktop, 0–40 points |
| `edgePadding` | Omitted | [Four separate margins](#screen-edge-padding), each 0–80 in `pt` or `px`. Takes precedence over `padding` |
| `drag` | `"Swap tiles"` | `"Swap tiles"`, `"Float window"` or `"Snap back"` |
| `dragToResize` | `true` | Drag an inside edge to resize neighboring tiles |
| `showFocusOutline` | `true` | Outline the focused window |
| `showDropOutline` | `true` | Preview a drop before letting go |
| `hideFocusWhenAlone` | `false` | Hide the focus outline with one visible window, including floaters in the count |
| `outlineColor` | `"accent"` | macOS accent or a six-digit sRGB color such as `"#2563EB"` |
| `outlineOpacity` | `100` | Shared opacity for both outlines, 0–100 percent |
| `refreshDock` | `true` | Restart the Dock once after an added display settles |
| `showNumber` | `false` | Show the desktop number in the menu bar for two seconds after a switch |
| `openAtLogin` | `false` | Request startup at login. macOS may require approval in Login Items |
| `raycastCommands` | `false` | Allow local action requests while Wahoo runs |
| `shortcuts` | `{}` | Overrides keyed by [action ID](reference.md) |
| `disabledKeys` | `[]` | IDs of shortcuts Wahoo should release |
| `rules` | `[]` | Saved app and exact-title overrides |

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
