#!/bin/zsh
# Startet den Simulator direkt aus dem Projektordner.
cd "$(dirname "$0")"
exec godot --path . "$@"
