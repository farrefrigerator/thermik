#!/bin/zsh
# Baut den fertigen Spielordner dist/Thermik für Windows und Mac.
# Den Ordner einfach auf den anderen Rechner kopieren (USB-Stick, Netzlaufwerk) und starten.
#   tools/build_all.sh          baut beide
#   tools/build_all.sh --zip    zusätzlich dist/Thermik.zip
set -e
cd "$(dirname "$0")/.."
ROOT=$PWD
OUT=dist/Thermik

# Programmstand: Datum plus Prüfsumme aller Skripte und Shader. Wer mitspielen will,
# braucht denselben Stand (das Spiel prüft das beim Beitreten).
SUM=$(cat project.godot scripts/**/*.gd shaders/**/*(.N) 2>/dev/null | shasum | cut -c1-8)
echo "$(date +%Y-%m-%d)-$SUM" > version.txt
echo "Version: $(cat version.txt)"

rm -rf "$OUT"
mkdir -p "$OUT"
timeout 300 godot --headless --path . --import >/dev/null 2>&1 || true
echo "Exportiere Windows …"
timeout 600 godot --headless --path . --export-release "Windows" "$ROOT/$OUT/Thermik.exe" 2>&1 | grep -iE "error|warn" || true
echo "Exportiere macOS …"
timeout 600 godot --headless --path . --export-release "macOS" "$ROOT/$OUT/Thermik.app" 2>&1 | grep -iE "error|warn" || true

[[ -f "$OUT/Thermik.exe" ]] || { echo "FEHLER: Thermik.exe fehlt"; exit 1; }
[[ -d "$OUT/Thermik.app" ]] || { echo "FEHLER: Thermik.app fehlt"; exit 1; }

# Beigaben: Anleitung, Starter für schwache Grafik, Firewall-Freigabe
cp tools/dist_files/LIESMICH.txt "$OUT/"
cp version.txt "$OUT/Version.txt"
for f in tools/dist_files/*.bat; do
	# Windows erwartet CRLF-Zeilenenden
	perl -pe 's/\r?\n/\r\n/' "$f" > "$OUT/$(basename "$f")"
done
cp tools/dist_files/*.command "$OUT/"
chmod +x "$OUT"/*.command

if [[ "$1" == "--zip" ]]; then
	rm -f dist/Thermik.zip
	(cd dist && ditto -c -k --keepParent Thermik Thermik.zip)
	echo "Zip: dist/Thermik.zip"
fi
du -sh "$OUT"/*
echo "Fertig: $OUT"
