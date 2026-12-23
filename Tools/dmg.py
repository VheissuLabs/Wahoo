"""Finder layout for dmgbuild. The app and artwork are built by release.sh."""

import os

app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
format = "UDZO"
filesystem = "HFS+"
size = "32M"
window_rect = ((180, 140), (640, 370))
background = os.path.join(defines["art"], "background.png")
icon = os.path.join(app, "Contents", "Resources", "Wahoo.icns")
icon_size = 112
text_size = 14
icon_locations = {"Wahoo.app": (158, 191), "Applications": (482, 191)}
