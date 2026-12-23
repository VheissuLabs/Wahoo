# Checking Wahoo on another Mac

The universal release targets macOS 14 and later. A successful build checks the target architecture and deployment version. Hardware reports help verify the private macOS interfaces Wahoo uses for Spaces and window IDs.

## Evidence for 0.1.1

| Environment | Checks |
| --- | --- |
| Apple silicon, macOS 27.4, one display | Native tests, live Space moves and reflow, Settings interaction, Homebrew upgrade from 0.1.0 and signed app launch |
| Intel slice under Rosetta on the same Mac | Read-only layout preview and command listing |
| Physical Intel Mac | Awaiting a hardware report |
| macOS 14 and other older supported versions | Awaiting version-specific reports |
| Multiple physical displays | Awaiting a hardware report |

## Development checks

The next build also passed the geometry, native controls, Settings, Carbon hotkey and script-command suites as arm64 and as x86_64 through Rosetta on macOS 27.4. Both slices target macOS 14. This covers simulated display layouts, including shared and separate Spaces. An actual Intel Mac and earlier operating systems still need separate testing.

## A five-minute check

1. Note the Wahoo version in General, macOS version, Mac chip, display arrangement and install method. Leave System Integrity Protection enabled. Use two ordinary desktops on the same display.
2. In Fib, open two disposable, resizable windows. Check both fit side by side. Open a third and check it lands below the second. Finder or Messages should stay floating with the default rules.
3. Move one tile to the other desktop from the Wahoo menu. Return by swiping. Check the original desktop reflows. Move another tile away and check the remaining tile fills the usable screen.
4. Move the windows back. Try one shortcut, a title-bar swap and an Option drag to float. Option-drag the floating window to a side edge to tile it again.
5. Pause Wahoo. Verify the outline disappears and the shortcuts are released. Resume and confirm the tiles return. Check any custom rules and bindings you depend on.

If you have an external display, include whether **Displays have separate Spaces** is on and whether windows reflow after disconnecting and reconnecting it. Wahoo can restart the Dock after a display connects. Turn off **General → Refresh the Dock when a display connects** first if you prefer.

[Share the result](https://github.com/VheissuLabs/Wahoo/issues/new?template=compatibility.md) with the steps you tried. Replace real titles with letters and leave out serial numbers, full logs and private file paths.

[Back to contributing](../CONTRIBUTING.md)
