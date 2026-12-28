#!/bin/zsh
# Alle Tests in mehreren Prozessen nebeneinander. Exitcode 1 bei Fehlern.
cd "$(dirname "$0")/.."
N=${1:-6}
D=$(mktemp -d)
typeset -a P
for i in $(seq 0 $((N - 1))); do
	godot --headless --path . -s tests/run_tests.gd -- --part=$i/$N > $D/$i.txt 2>&1 &
	P+=($!)
done
timeout 100 godot --headless --path . res://tests/ui_tests.tscn > $D/ui.txt 2>&1 &
P+=($!)
bad=0
for q in $P; do wait $q || bad=1; done
grep -hE "^    \[|FEHLER|SCRIPT ERROR" $D/*.txt | sort -u | head -40
cat $D/*.txt | sed -nE 's/.*\(([0-9.]+) s\)$/\1/p' | LC_ALL=C sort -rn | head -1 | sed 's/^/längster Test: /'
grep -h "Prüfungen bestanden" $D/*.txt | LC_ALL=C awk '{a+=$1; b+=$4} END {print a " Prüfungen bestanden, " b " fehlgeschlagen"}'
grep -q "SCRIPT ERROR" $D/*.txt && bad=1     # abgebrochener Test
rm -r $D
exit $bad
