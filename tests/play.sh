#!/bin/zsh
# Prüfung im laufenden Spiel (Landung mit Taste und Maus, Tasten, Menü, Blase, Wertungen), nebeneinander
cd "$(dirname "$0")/.."
D=$(mktemp -d)
typeset -a P
for t in taste maus rest geraet neu platz geist; do
	timeout 90 godot --headless --path . -- --play-test=$t > $D/$t.txt 2>&1 &
	P+=($!)
done
bad=0
for q in $P; do wait $q || bad=1; done
grep -hE "^    (ok|FEHLER)|SCRIPT ERROR|PLAYTEST" $D/*.txt
grep -q "SCRIPT ERROR" $D/*.txt && bad=1
rm -r $D
exit $bad
