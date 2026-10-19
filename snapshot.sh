#!/bin/sh
# Renders the app's window to PNGs: ./snapshot.sh <output-dir> [pane,pane,...]
# Pane IDs are the ids in MacOSSettings/App/PaneRegistry.swift ("grid" = icon view). Omit for all.
# Set DERIVED to use a different build folder (default: build/main).
APP="${DERIVED:-build/main}/Build/Products/Debug/System Preferences Classic.app/Contents/MacOS/System Preferences Classic"
if [ -n "$2" ]; then "$APP" -snapshot "$1" -panes "$2" 2>/dev/null; else "$APP" -snapshot "$1" 2>/dev/null; fi
