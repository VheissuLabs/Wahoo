# Scroll prototype

## Real windows in Wahoo 0.10.0 and later

Choose **Scroll** in Settings → Layout or the menu bar. The [layout guide](../../README.md#scroll) describes navigation, resizing and the single-display limit for Columns. The standalone demo below is independent of this setting.

Run `make test-scroll-live` on a single display with Accessibility enabled. It temporarily takes focus using four disposable windows, checks navigation, sizing, reordering, maximize and restoration, and closes the fixtures.

## Standalone demo

Run `make scroll-demo` at the Wahoo repository root. For a Finder-launchable copy, run `make scroll-app` and open `.cache/Scroll.app`. This standalone accessory app creates five sample windows on the primary display. It only handles local input and never manages your real windows. It does not read or write Wahoo settings. Click any column to focus it. Escape or Q quits the demo.

| Input | Action |
| --- | --- |
| Left / Right or horizontal trackpad scroll | Focus the previous or next column |
| Shift + Left / Right | Move the focused column with its width |
| 1 / 2 / 3 / 4 | Set the focused width to one third, half, two thirds or full |
| N / W | Insert to the right or close the current column (1–10 columns) |
| E | Compare free scrolling with simulated 40-point edge constraints |

Try pressing Right twice, then 3. The viewport moves just enough to reveal the focused column. Its neighbors keep their widths. The demo clips the artwork at display edges, hides fully parked windows and honors Reduce Motion. It uses no animation timer when settled.

## Feasibility

`make test-scroll` runs layout assertions and exercises the demo with transparent test windows. `make probe-scroll` requires Accessibility permission for the test host. It measures actual WindowServer frames for a separate disposable LiveTiler process using Wahoo’s placement code. No other app is targeted.

On this Mac a 1,440-point-wide test window accepted half-visible positions. When requested entirely outside the 3,200-point display it stopped at x = −1,400 or x = 3,160. The observed 40 points are specific to this test. Other apps, displays and OS versions may behave differently. The demo can hide its own windows. Production would need a reliable way to park and restore third-party windows without exposing edges, losing focus or interfering with adjacent displays. The integrated layout reserves a 48-point edge on overflowing strips.
