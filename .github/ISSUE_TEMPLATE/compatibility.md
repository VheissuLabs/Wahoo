---
name: Compatibility report
about: Report a successful or partial test on a particular Mac
title: ""
---

<!-- See docs/compatibility.md for the steps. Please omit serial numbers, full logs, real window titles and private paths. -->

## Environment

<!-- General → Diagnostics → View Summary can help with these details. The app architecture alone cannot distinguish Rosetta from physical Intel hardware. -->

- Wahoo version and install method
- macOS version
- Apple silicon, physical Intel or Rosetta
- Display count, arrangement and separate Spaces setting

## Checks

Use pass, fail or skipped for each step.

- Startup and Accessibility
- Reopening a test app with another tile present
- Pinwheel (Fib through 0.2.0) with two or three tiles and a floating window
- Tall, Wide or Centered and Make primary, if available
- Move between desktops and reflow on return
- Shortcut, swap and Option-drag
- Pause and resume
- Display reconnect, if tested

## Anything unexpected?

Include steps that reproduce a failure and the behavior you expected.
