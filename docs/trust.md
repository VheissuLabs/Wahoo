# Before you give Wahoo Accessibility access

Wahoo uses Accessibility to read and change windows in other apps. That is a broad permission. This guide covers Wahoo 0.8.4. Earlier guides are available for [0.8.3](https://github.com/VheissuLabs/Wahoo/blob/v0.8.3/docs/trust.md), [0.8.2](https://github.com/VheissuLabs/Wahoo/blob/v0.8.2/docs/trust.md), [0.8.1](https://github.com/VheissuLabs/Wahoo/blob/v0.8.1/docs/trust.md), [0.8.0](https://github.com/VheissuLabs/Wahoo/blob/v0.8.0/docs/trust.md), [0.7.0](https://github.com/VheissuLabs/Wahoo/blob/v0.7.0/docs/trust.md), [0.6.0](https://github.com/VheissuLabs/Wahoo/blob/v0.6.0/docs/trust.md), [0.5.0](https://github.com/VheissuLabs/Wahoo/blob/v0.5.0/docs/trust.md), [0.4.1](https://github.com/VheissuLabs/Wahoo/blob/v0.4.1/docs/trust.md), [0.4.0](https://github.com/VheissuLabs/Wahoo/blob/v0.4.0/docs/trust.md), [0.3.5](https://github.com/VheissuLabs/Wahoo/blob/v0.3.5/docs/trust.md), [0.3.4](https://github.com/VheissuLabs/Wahoo/blob/v0.3.4/docs/trust.md), [0.3.3](https://github.com/VheissuLabs/Wahoo/blob/v0.3.3/docs/trust.md), [0.3.2](https://github.com/VheissuLabs/Wahoo/blob/v0.3.2/docs/trust.md), [0.3.1](https://github.com/VheissuLabs/Wahoo/blob/v0.3.1/docs/trust.md), [0.3.0](https://github.com/VheissuLabs/Wahoo/blob/v0.3.0/docs/trust.md), [0.2.0](https://github.com/VheissuLabs/Wahoo/blob/v0.2.0/docs/trust.md) and [0.1.1](https://github.com/VheissuLabs/Wahoo/blob/v0.1.1/docs/trust.md).

**Wahoo runs locally.** The app has no account, analytics, crash uploader or built-in update check. It does not send your window titles, shortcuts, settings or logs to VheissuLabs. It can manage windows offline with System Integrity Protection enabled. Downloads, Homebrew, macOS security checks and optional tools such as Raycast have their own network behavior.

## What Wahoo can see and change

| Feature | What happens on your Mac | Check the code |
| --- | --- | --- |
| Tiling and focus | Wahoo reads app names, window titles, identifiers, sizes, positions, visibility, focus and desktop membership. It checks inactive desktops as well, so the space a window leaves can close up. It moves, resizes and focuses windows. | [Inventory](../Inventory.swift) · [Accessibility](../WindowAccess.swift) · [Window events](../WorkspaceEvents.swift) |
| [Match macOS](configuration.md#window-spacing) | When spacing is on and Match macOS is selected, Wahoo reads two local Window Manager preferences, `EnableTiledWindowMargins` and `TiledWindowSpacing`. It never writes to either. | [Spacing](../Preferences.swift) · [Layout updates](../Controls.swift) |
| Browser detection | When a title matches a settings panel, Wahoo checks whether the app declares support for both HTTP and HTTPS in its local bundle. It remembers the result in memory. This check never reads the address bar, page content or browsing history. | [Window inspection](../WindowAccess.swift) · [Placement rules](../Rules.swift) |
| Desktop moves | Wahoo reads Mission Control shortcuts and Dock assignments. It can briefly assign an app to a Space, send a Control–number shortcut or simulate a title-bar drag and restore the pointer. It checks Accessibility hit targets beside window controls or a title before dragging. It uses private macOS interfaces that can change with an OS update. | [Spaces](../NativeSpaces.swift) · [Desktop keys](../DesktopKeys.swift) · [Drag](../Titlebar.swift) · [Private interfaces](../Bridge.m) |
| Shortcuts | Wahoo registers each enabled combination with macOS, up to two per action. It has no system-wide typing recorder. When you edit a shortcut, a temporary listener handles key presses delivered to Wahoo while the recorder is open. | [Registration](../KeyBridge.swift) · [Recorder](../ShortcutSettings.swift) |
| Settings search | Wahoo compares your query locally with setting names, configured shortcuts and built-in command names. It keeps no search history. Only the separate filter inside Window Rules searches your saved app and title rules. The outline sample draws example windows. | [Search](../SearchSettings.swift) · [Rules](../RuleSettings.swift) · [Sample](../LayoutSettings.swift) |
| Mouse and outlines | A global mouse monitor observes left-button presses, drags and releases. Wahoo checks pointer position, modifier keys and window frames to decide where to drop a window. The focus outline uses the focused window’s ID, frame and the display’s usable area. macOS handles overlap with popups. Wahoo does not read suggestions, take screenshots or record screen contents. | [Mouse handling](../Controls.swift) · [Focus](../FocusIndicator.swift) · [Outline](../WindowOutline.swift) · [Drop preview](../DropOutline.swift) |
| Workspace Memory | Off by default. On first enabling it in Settings, you decide whether Wahoo may return a single window to its previous desktop or display. Only **Return and follow** can automatically switch desktops. For a focused window, Wahoo checks its saved Space, uses the matching Control–number shortcut in Mission Control and can raise the returned window. It checks the system’s left-click count to avoid taking focus after a new click. Background windows return quietly. No automatic return simulates a drag or launches an app. | [Restore checks](../WorkspaceMemory.swift) · [Native transfer](../Tiler.swift) · [Switching](../NativeSpaces.swift) |
| Display changes | By default, Wahoo restarts the Dock once when an added display settles. The Dock may briefly disappear. Turn off **General → Refresh the Dock when a display connects** to keep display retiling without the restart. | [Display changes](../DisplayChanges.swift) · [Dock restart](../WorkspaceEvents.swift) |
| Raycast | Off by default. When enabled, other local processes in your login session can also request the same predefined actions. The command interface accepts an action name and returns a status. **Copy Folder Path** writes the script directory to the clipboard when clicked. | [Actions](../Raycast.swift) · [Settings](../RaycastSettings.swift) · [Scripts](../Tools/raycast.sh) |
| Installation | Wahoo checks the local Wahoo cask directory for a link to the running app. **Copy Command** copies a Homebrew upgrade command. You decide when to run it. For direct downloads, **View Latest Release** opens GitHub in your browser. | [Updates](../UpdateSettings.swift) |
| Support summary | **General → Diagnostics → View Summary** shows versions, app architecture, installation type, display and Spaces settings, layout, permission status and counts. **Copy Summary** puts the reviewed text on the clipboard. Wahoo never submits a report. | [Summary fields](../SupportSettings.swift) · [Example](troubleshooting.md#inspect-the-running-setup) |

## What stays on disk

- **Settings and rules** live in `~/.config/wahoo/config.json` by default. The app reads window titles while running. When you save an exact-title rule, that title becomes part of the file. Titles can contain names of documents, clients or conversations. An app-wide rule avoids saving a title. Check your rules before syncing or publishing dotfiles. [Configuration and migration](configuration.md) · [File handling](../Configuration.swift)
- **Layout settings** include your default, numbered desktop choices and custom pane sizes and positions. Choosing Mirrored saves `pinwheelDirection` in the same file. Wahoo uses current window positions to recognize an existing grid on launch. With Workspace Memory off, Wahoo saves no layout history. Choosing a layout from the keyboard or Raycast also updates that default. Window positions and identities stay out of portable layout settings. [Primary panes](configuration.md#primary-panes)
- **[Workspace Memory](workspace-memory.md)** saves arrangements separately in `~/Library/Application Support/Wahoo/WorkspaceMemory/arrangements.json` when enabled. The file includes app bundle IDs, display and Space IDs, layout choices, tile order, divider ratios and relative floating frames. It contains no window titles, document paths, screenshots, process IDs or window numbers. App IDs can reveal which software you use. Wahoo keeps up to eight display setups, with up to 128 app locations and 64 tile groups per setup. Turning the feature off keeps the file. **General → Forget…** disables the feature and deletes it. [Storage](../WorkspaceStore.swift) · [Layout encoding](../WorkspaceLayout.swift)
- **Exported settings** include saved window rules, including any exact titles. You choose where the copy is saved. Importing or resetting replaces the active file after review. Check whether an import requests login startup, Dock refresh, Workspace Memory or local Raycast commands. Saved arrangements stay out of exports. [Review screen](../ConfigurationTransferSettings.swift)
- **Diagnostics** go to `~/Library/Logs/Wahoo.log`. The app keeps roughly the last 6,000 characters plus the newest entry. Messages can include timestamps, permission status, shortcut counts, window IDs, desktop numbers, display changes and errors. **General → Show Log** reveals it in Finder. [Log writer and diagnostic commands](../main.swift)
- **Local macOS preferences** include the Settings window frame, sidebar width and login item registration. Double-clicking the sidebar divider clears its saved width. Earlier builds may also have left preferences or `~/Library/Application Support/Wahoo/rules.json` on disk. Wahoo can import those when it first creates the config. [Settings window](../SettingsWindow.swift) · [Login](../GeneralSettings.swift)
- **One running copy** uses an empty `~/Library/Application Support/Wahoo/manager.lock` file. The running app holds a lock on that file, shared across release and local builds. It contains no settings. macOS releases the lock when the app exits. [Startup check](../ManagerLock.swift)

The **Check layout** popover can show the local app names behind a delay. It keeps those names in memory and excludes window titles. Review any screenshots before sharing. If you report a problem, share only the relevant lines. Terminal diagnostics can show app names, active windows and desktop details.

## Stay in control

- **Pause Wahoo** suspends tiling, outlines, shortcut registration and display recovery. The app stays open and retains its permissions and observers.
- When macOS reports a locked or background login, Wahoo skips tiling scans, defers display recovery and refuses local commands. It checks the current session state again when the desktop returns. [Session check](../WorkspaceEvents.swift)
- To stop Wahoo completely, choose **Quit Wahoo**. To keep it from reopening at login, turn off **General → Open Wahoo at login** before quitting.
- To revoke access, open **System Settings → Privacy & Security → Accessibility** and turn off Wahoo. [Apple’s guide to Accessibility access](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac)
- Removing the app leaves your configuration, saved workspaces and logs on disk. **Show File** reveals the active config. If you use symlinks, check where they lead before deleting anything.

## Check a download

Compare the SHA-256 of the file you downloaded with the matching entry in `SHA256SUMS` on the [same release](https://github.com/VheissuLabs/Wahoo/releases). For example, in the directory containing the disk image, run

```sh
shasum -a 256 Wahoo-0.8.4.dmg
```

After copying the app to Applications, you can check its signature and ask macOS to assess it before opening it.

```sh
codesign --verify --strict --all-architectures /Applications/Wahoo.app
spctl --assess --type execute --verbose=2 /Applications/Wahoo.app
```

The distributed build should be accepted as a notarized Developer ID app. The checksum lets you compare your file with the published download. The signature and [Gatekeeper assessment](https://support.apple.com/guide/security/gatekeeper-and-runtime-protection-sec5599b66df/web) check the signed app. These checks do not establish that a binary was built from a particular source commit. To review the implementation yourself, use the matching release tag and the [build instructions](../README.md#building-and-testing).

[Back to Wahoo](../README.md)
