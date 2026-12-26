# SPDX-License-Identifier: GPL-3.0-or-later
# How the installer's window looks. `./build.sh dmg` gives this to dmgbuild.
# Applications lands on the cloud in Mac/art/window.png.
format = "UDZO"
filesystem = "HFS+"
files = ["build/Perch.app"]
symlinks = {"Applications": "/Applications"}
icon = "Mac/Perch.icns"
background = "Mac/art/window.png"  # window@2x.png beside it is for sharp screens
default_view = "icon-view"
window_rect = ((240, 160), (720, 488))  # 456 for the picture, 32 for the title
icon_size = 104
text_size = 13
icon_locations = {"Perch.app": (190, 256), "Applications": (530, 252)}
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
