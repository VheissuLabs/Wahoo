# Checking Wahoo on another Mac

The universal release targets macOS 14 and later. A successful build checks the target architecture and deployment version. Hardware reports help verify the private macOS interfaces Wahoo uses for Spaces and window IDs.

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

## A five-minute check

1. Note the Wahoo version in General, macOS version, Mac chip, display arrangement and install method. Leave System Integrity Protection enabled. Use two ordinary desktops on the same display.
2. In Fib, open two disposable, resizable windows. Check both fit side by side. Open a third and check it lands below the second. Finder or Messages should stay floating with the default rules.
3. Move one tile to the other desktop from the Wahoo menu. Return by swiping. Check the original desktop reflows. Move another tile away and check the remaining tile fills the usable screen.
4. Move the windows back. Try one shortcut, a title-bar swap and an Option drag to float. Option-drag the floating window to a side edge to tile it again.
5. Pause Wahoo. Verify the outline disappears and the shortcuts are released. Resume and confirm the tiles return. Check any custom rules and bindings you depend on.

If you have an external display, include whether **Displays have separate Spaces** is on and whether windows reflow after disconnecting and reconnecting it. Wahoo can restart the Dock after a display connects. Turn off **General → Refresh the Dock when a display connects** first if you prefer.

[Share the result](https://github.com/VheissuLabs/Wahoo/issues/new?template=compatibility.md) with the steps you tried. Replace real titles with letters and leave out serial numbers, full logs and private file paths.

[Back to contributing](../CONTRIBUTING.md)
