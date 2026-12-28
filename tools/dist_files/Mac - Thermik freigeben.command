#!/bin/zsh
# Nur noetig, wenn macOS meldet, Thermik sei beschaedigt oder koenne nicht geoeffnet werden
# (passiert nach AirDrop oder Download, nicht beim Kopieren per USB-Stick).
cd "$(dirname "$0")"
xattr -dr com.apple.quarantine Thermik.app 2>/dev/null
echo "Thermik.app ist freigegeben und startet jetzt."
open Thermik.app
