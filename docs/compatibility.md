# Checking Wahoo on another Mac

Current builds target macOS 26 and later on Apple silicon and Intel. Earlier release notes below retain their original deployment targets. A successful build checks the target architecture and deployment version. Hardware reports help verify the private macOS interfaces Wahoo uses for Spaces and window IDs.

## 0.10.4 Dock auto-hide

On Apple silicon running macOS 27.4, macOS reserved 64 points for an auto-hidden Dock on the left. With 12 points of padding, the first tile started at 76 points. The patched build restored 12-point margins on both sides and kept the 10-point gap between tiles. Automated checks cover left, right and bottom placement, a visible Dock, safe insets and a secondary display with a negative origin.

## 0.10.3 focus outline

On Apple silicon running macOS 27.4, the live outline test checked the stacking order around a disposable window with and without an attached suggestion panel. A screen-edge outline used one foreground panel when unobstructed. The exterior moved behind the window when the suggestion panel overlapped it. Rendering tests covered all 16 edge combinations at 1× and 2×. The Intel build was checked statically.

## Mission Control detection after 0.10.1

On macOS 27.3.1, a user reported that 0.10.1 showed “Last scan · Mission Control detected” on an ordinary desktop. That build treated a display-sized Dock window at layer 20 as Mission Control on macOS 27. The updated detector ignores that window on all versions.

On Apple silicon running macOS 27.4, Mission Control showed a display-sized WindowManager window at layer 19. It disappeared when the app windows returned to their normal frames. A live check confirmed that the full inventory, fresh focus scan and cached focus scan detected Mission Control and cleared on exit. The change still needs verification on 27.3.1.

## 0.10.1 testing on macOS 26.6.2

On an Apple silicon VM running Tahoe 26.6.2 (25G83), the signed 0.10.0 release left Terminal windows untiled and logged “Exit Mission Control first” on an ordinary desktop. The Dock kept a display-sized layer 20 window visible. Opening Mission Control added display-sized windows at layers 18 and 20. Closing it removed both additions.

The development build uses layer 18 on macOS 26. On the same VM it tiled two Terminal windows after Accessibility approval, added a third Pinwheel tile, paused during Mission Control and returned to a two-window split when the third window closed. This test used one virtual display. It did not cover Herdr, physical Mac hardware or an incomplete Accessibility inventory.

## Apple silicon and Rosetta

The DMG and ZIP downloads for 0.1.0 and 0.1.1 passed a check of every Mach-O file in each app. Each contained only one compiled executable with both arm64 and x86_64 code. The Raycast commands are shell scripts. The Homebrew installation of 0.1.1 matched both downloads and ran as ARM64 on Apple silicon.

Earlier testing deliberately ran the Intel code on Apple silicon. This can trigger a [macOS 28 warning](troubleshooting.md#macos-says-app-update-required). The [release check](../Tools/verify-universal.sh) now inspects both architectures without executing either. Full macOS 28 behavior remains untested.

## Evidence for 0.1.1

| Environment | Checks |
| --- | --- |
| Apple silicon, macOS 27.4, one display | Native tests, live Space moves and reflow, Settings interaction, Homebrew upgrade from 0.1.0 and signed app launch |
| Intel slice under Rosetta on the same Mac | Read-only layout preview and command listing |
| Physical Intel Mac | Awaiting a hardware report |
| macOS 14 and other older supported versions | Awaiting version-specific reports |
| Apple silicon, macOS 27.4, two displays sharing Spaces | After connecting a second display, the installed Homebrew copy reported six windows, zero incomplete desktops and a full-width terminal on Desktop 3 |

## Evidence for 0.2.0

On macOS 27.4 the native Apple silicon tests covered geometry, controls, Settings, Carbon hotkeys and all 40 script commands. The release build checks arm64 and x86_64 code statically. Both target macOS 14. Earlier development builds also ran under Rosetta. No Intel hardware results are available for 0.2.0.

The interactive Settings check stepped the preview slider from 1 to 10 and adjusted each edge. Both layouts passed preview checks at 1× and 2×. On a 2× display, two disposable windows on an inactive desktop kept their shared gap and returned to their original frames. Odd pixel margins could round to whole points.

On an Apple silicon Mac with two physical displays and **Displays have separate Spaces** off, disposable windows moved to the other display and back. The test checked both layouts, unchanged active Spaces and exact restoration. The same session passed live resize, maximize, undo, mouse drops, inactive desktop reflow and Settings interaction. Window frames in the installed app’s read-only preview matched before and after the test.

Separate Spaces across displays have been checked with simulated layouts only. A physical Intel Mac and earlier macOS releases still need separate testing. The script checks exercise a local command receiver outside the Raycast app.

## Evidence for 0.3.0

On Apple silicon running macOS 27.4, four disposable windows on an ordinary desktop matched the expected WindowServer frames in Tall (left and right), Wide (top and bottom) and Centered. The main display had a fullscreen app open. The active Spaces stayed in place on the completed run. The installed app reported the same window frames before and after the check.

With an ordinary desktop active on each display, live tests also covered moving a window between displays and back, retiling an inactive desktop, closing a window offscreen, dragging and resizing tiles, undo, and the three-window Pinwheel split.

The Settings test exercised all five layout cards, desktop overrides, pane adjustments, cancellation and reset. All 44 bundled scripts passed against an isolated receiver outside Raycast. Optimized app builds for arm64 and x86_64 passed static checks with a macOS 14 deployment target. Intel hardware and macOS 14 runtime testing remain open.

## Evidence for 0.3.1

On Apple silicon running macOS 27.4 with two displays, a disposable window changed its title to “Settings — Example”. Accessibility reported the new title and WindowServer confirmed both tiles kept their frames. Live tests also covered display moves, reflow on an inactive desktop, mouse drops and all five layouts.

Separate tests supplied sample titles to the placement rules using local app metadata. A browser window titled “Settings” stayed tiled, a native app’s “Preferences” window defaulted to floating, and explicit rules still took priority. Simulated title changes covered all five layouts on active and inactive desktops.

The universal app passed static checks for arm64 and x86_64 with a macOS 14 deployment target. Runtime testing on Intel hardware and older macOS releases remains open.

## Evidence for 0.3.2

On Apple silicon running macOS 27.4 with two displays, a disposable window showed and dismissed a translucent child panel over its lower edge. The focus outline cleared the covered segment and restored it without a change of focus. Both windows stayed in place. The test used a sample panel, so app-specific suggestion windows still benefit from user reports.

Rendering tests verified transparent pixels under overlapping panels, a visible border beside them, and a full outline during drag previews. Geometry tests covered all four edges, zero screen padding and a secondary display above and to the left of the primary.

## Evidence for 0.3.3

On Apple silicon running macOS 27.4 with two displays, a disposable app showed its window before exposing its Accessibility subrole. Wahoo waited without moving its neighbor, then placed both windows on the first retry. The live test also checked all five layouts, a display move and an inactive desktop reflow. The installed app reported the same window positions before and after the run.

In a separate controlled comparison, the test app withheld its subrole for 30, 100 or 200 ms. The test invoked each version’s tiler with a 450 ms fallback timer and no further window notifications. It measured the interval from the first successful Accessibility probe to confirmation of both window frames by WindowServer.

| Delay introduced by the test app | Wahoo 0.3.2 | Wahoo 0.3.3 |
| --- | ---: | ---: |
| 30 ms | 2,284 ms | 78 ms |
| 100 ms | 2,227 ms | 91 ms |
| 200 ms | 2,119 ms | 171 ms |

These are individual observations on one Mac. App startup time, notifications and load vary. A physical Intel Mac and older macOS releases still need separate testing.

## Evidence for 0.3.4

On Apple silicon running macOS 27.4 with two displays, a disposable app enforced a minimum width of 877 points in an 864-point work area. Wahoo kept the window in the layout and stopped retrying after three failed attempts. After the app released its minimum and the window moved to another desktop, Wahoo resized it and split that inactive desktop with a second window without overlap.

Geometry tests covered all five layouts with a window 13 points too wide, too tall or both. They also checked stale sizes on inactive desktops and a move to a smaller work area. Apps can still enforce a minimum that leaves too little room for a particular split.

## Evidence for 0.3.5

In an offscreen rendering test at 2× scale, a simulated menu with a 457-point window frame caused 0.3.4 to clear 918 pixels of the top border. With the same frame, 0.3.5 cleared zero. A 324-point suggestion strip crossing the bottom border still cleared 652 pixels, including the one-point margin on each side. The gap closed when the strip went away.

Tests also covered a large floating panel across a corner, a hidden panel, a strip on another desktop and a strip shared across desktops. On Apple silicon running macOS 27.4, a disposable app showed and dismissed a translucent child panel while its window stayed in place. These checks used test windows and window measurements. Individual apps may draw popups differently.

## Evidence for 0.4.0

On Apple silicon running macOS 27.4, disposable windows switched from Clockwise to Mirrored and back. The checks covered two columns, a three-window stack and a four-window grid. Settings tests exercised the direction picker and the preview slider. Preview geometry checks covered both directions at 1× and 2×.

Simulated relaunches preserved all 742 grids that fit the available space, split evenly between directions. These checks used one to 24 tiles, four display areas and four gap sizes. Another 26 combinations had too little room for the requested grid. A separate simulation exercised 24,000 layouts across two desktop areas with direction changes, swaps, floating windows and manual stacks.

The universal build targets macOS 14 and later. The Intel slice was checked statically. Runtime tests used Apple silicon.

## Evidence for 0.4.1

An interactive Settings test on Apple silicon running macOS 27.4 reproduced the extra direction row in 0.4.0. In 0.4.1 the test selected Dwindle, Tall, Wide and Centered and checked that the label and both choices disappeared. Returning to Pinwheel restored Mirrored. The test also covered a desktop assigned to Pinwheel while Dwindle was the default.

## Evidence for 0.5.0

On Apple silicon running macOS 27.4, hidden Settings windows exercised all six panes. Checks covered keyboard navigation, custom shortcut lookup, unassigned actions, Escape, the native Pinwheel direction controls and all three groups of bundled Raycast commands. Search found every top-level configuration field and all 44 command titles. The test opened results without writing preferences or taking focus. Light and dark previews covered the standard size and the 760 × 540 minimum.

Disposable windows exercised all five layouts, Mirrored Pinwheel, a move between displays, reflow on an inactive desktop and the focus outline under a popup. The universal build passed static checks for arm64 and x86_64 with a macOS 14 deployment target. Runtime tests on Intel hardware and earlier macOS versions remain open.

## Evidence for 0.6.0

On Apple silicon running macOS 27.4, a hidden Settings window exercised a divider drag, reopening at the saved width, resizing to 760 × 540, restoring the preferred width and double-clicking to reset. All six panes were rendered in light and dark appearances. The test kept keyboard focus in the original app and used isolated preferences.

The shortcut tests exercised 44 actions with 88 combinations through a simulated registration service. They checked both focus bindings, secondary-only actions, conflicting keys, cancellation, clearing and config round trips. Separate tests delivered Carbon events inside the test process and ran the 44 Raycast scripts against a test receiver. The checks did not require an external keyboard layer. Intel hardware and older macOS releases still need independent testing.

## Evidence for 0.7.0

On Apple silicon running macOS 27.4, the Settings tests exercised the native sidebar, Back and Forward, search, both shortcut slots and the Spacing switch. All six panes were rendered in light and dark appearances. A test with a simulated system margin verified that switching back to Custom restored the saved gap and all four pixel margins. The configuration tests checked that system changes leave the file untouched.

With two displays connected, two disposable windows changed from their original spacing to zero, then 13 points, then zero. Both returned to their original positions and sizes. Live checks also covered moves between displays and reflow on inactive desktops. Separate simulations preserved manual swaps and floating windows through spacing changes in all five layouts.

The universal app targets macOS 14 and later. Both architectures were checked statically. Runtime checks on Intel hardware and older macOS releases remain open.

## Evidence for 0.8.0

On Apple silicon running macOS 27.4 with one physical display, disposable apps reopened in both launch orders. WindowServer confirmed that the swapped 60/40 split in Mirrored Pinwheel and the floating window returned to their saved frames. A separate test returned a single window to an inactive Space and verified that the active desktops stayed in place.

Simulations covered 550 tile arrangements across all five layouts, plus unplugging and reconnecting a display, shared and separate Spaces, multiple windows from one app, missing Space identifiers and interrupted returns. Restoring a saved arrangement on multiple physical displays, a full Mac reboot, Intel hardware and earlier macOS versions still need independent checks. Both architectures passed static checks with a macOS 14 deployment target.

The Settings tests exercised the choice prompt, cancellation, changing the return preference and clearing saved workspaces. The setup instructions were checked against the Script Commands pane and folder picker in Raycast 2.18.1.0. All 44 bundled commands ran against an isolated test receiver outside Raycast.

## Evidence for 0.8.1

On Apple silicon running macOS 27.4, tests checked a fresh install, upgrades with full and partial configuration files, and migration from preferences that predate the JSON file. All nine Control–Shift move bindings dispatched to the correct destination in the keyboard test. Switching to Classic and back released the old combinations. Interaction tests confirmed that extra Wahoo switching keys start off and window moves start on.

The signed 0.8.0 app accepted the 0.8.1 example config. The signed 0.8.1 app accepted the 0.8.0 example. Tests covered custom secondary shortcuts, disabled bindings and a Control–Shift–number shortcut already used by another action. Saving an unrelated edit preserved those choices. Live tests used disposable windows on one physical display. Both architectures passed static checks. Intel hardware and older macOS versions still need runtime testing.

## Evidence for 0.8.2

On Apple silicon running macOS 27.4, a disposable app attached a child panel across its lower edge. WindowServer reported the child in front of its parent and the focus outline behind both, including after Wahoo refreshed the outline. Closing the panel left the outline and both test windows in place. This check used a test panel. Individual apps control their own shadows and translucency.

Offscreen tests compared all 16 combinations of window edges touching the usable screen boundary at 1× and 2×. Each rendered outline matched the uninterrupted reference pixel for pixel. On one physical display, a separate check verified window order and bounds at 0, 1.5 and 4 points of padding across all 16 combinations. Dismissing the outline removed every piece. Both architectures passed static checks. Intel hardware and older macOS versions still need runtime testing.

## Evidence for 0.8.3

On Apple silicon running macOS 27.4 with two displays and separate Spaces, a disposable foreground window returned to its saved desktop. The test checked the active Space and the window with keyboard focus, then switched back. A second display stayed on its original desktop. Background returns in both modes left both active desktops unchanged.

On the same Mac, the test placed a disposable window partly across the display boundary using Accessibility and supplied the corresponding drag coordinates. Wahoo tiled the window on the destination display and stored the new location. Simulated tests covered a temporary disappearance during a Space change, an immediate move back, a focus shortcut during launch, a failed switch and display drops with shared and separate Spaces. Both architectures passed static checks. Runtime checks used Apple silicon only.

## Evidence for 0.8.4

On Apple silicon running macOS 27.4 with two displays, the live tests checked that selecting text kept the focus outline and moving the window cleared it. Swap previews, Option edge snaps and three-window corner previews matched the resulting layouts. A partial drop across displays tiled the window on its new display and updated its saved home.

A separate read-only comparison on this Mac measured CPU time for inventory scans with a 450 ms pause between scans. Reading native window dictionaries reduced the average from 3.30 ms to 2.43 ms over 24 scans per version after warmup. This comparison isolated the dictionary change before the other optimizations. Total CPU and memory use depend on the workload.

## Evidence for 0.9.0

During a keyboard-triggered Space transition, the Messages window and its outline maintained a five-point horizontal gap at every sampled frame where both were visible. Simulated tests also covered reversing a swipe and missing Accessibility coordinates.

On Apple silicon with two displays, the live test moved disposable windows through Accessibility and supplied pointer coordinates for a top-edge drag and a downward drag. Both previews matched the final frames and the neighboring tile kept its position. The Settings probe toggled both options. These automated checks did not exercise a physical title bar double-click.

## Evidence for 0.9.1

On Apple silicon running macOS 27.4, a live Mission Control check showed the focus outline returning when the focused window regained its original frame, before the Dock removed the overview. Automated checks cover pauses, reversals and horizontal Space transitions. The Intel slice was checked statically.

## Evidence for 0.10.0

On Apple silicon, four disposable windows exercised Scroll navigation, reordering, width changes, maximize and restore. Full Width filled the usable area and switching back recovered the previous column width. Automated tests covered desktop overrides and the multi-display fallback. Intel verification was static.

## A five-minute check

If you’re installing Wahoo for the first time, [start with two empty windows](trying-wahoo.md). For a compatibility report, include the following checks where possible.

1. Note the Wahoo version in General, macOS version, Mac chip, display arrangement and install method. Leave System Integrity Protection enabled. Use two ordinary desktops on the same display.
2. In Pinwheel (Fib through 0.2.0), open two disposable, resizable windows. Check both fit side by side. With the default clockwise order, the third window should land below the second. Try Finder as the third tile. Add a Float rule for Finder and check that the first two tiles fill the space again. Remove the test rule afterward.
3. Move one tile to the other desktop from the Wahoo menu. Return by swiping. Check the original desktop reflows. Move another tile away and check the remaining tile fills the usable screen.
4. Move the windows back. Try one shortcut, a title-bar swap and an Option drag to float. Option-drag the floating window to a side edge to tile it again.
5. Pause Wahoo. Verify the outline disappears and the shortcuts are released. Resume and confirm the tiles return. Check any custom rules and bindings you depend on.

In Wahoo 0.4.0 or later, try [**Mirrored**](configuration.md#pinwheel-direction) with four test windows in opening order. Check for `2 1 / 3 4`. Open a fifth window, swap two tiles and relaunch Wahoo. The windows should stay in place. Restore your preferred direction afterward.

If Tall, Wide or Centered is available, try it on one desktop with three windows. Focus a secondary tile, choose **Arrange window → Make primary**, then **Undo layout change**. Check that the original arrangement returns.

If you use [Workspace Memory](workspace-memory.md), try a 60/40 split with two different single-window apps. Quit one and reopen it. Check the divider and app order. Include which return option you selected and whether you changed displays.

If you have an external display, include whether **Displays have separate Spaces** is on and whether windows reflow after disconnecting and reconnecting it. Wahoo can restart the Dock after a display connects. Turn off **General → Refresh the Dock when a display connects** first if you prefer.

[Share the result](https://github.com/VheissuLabs/Wahoo/issues/new?template=compatibility.md) with the steps you tried. Replace real titles with letters and leave out serial numbers, full logs and private file paths.

[Back to contributing](../CONTRIBUTING.md)
