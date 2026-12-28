#!/bin/bash
# Schritt 1: aus den OpenStreetMap-Auszügen die Ebenen für die NRW-Karte herausfiltern.
#   tools/map/1_osm.sh <Ordner mit nrw.osm.pbf, nds.osm.pbf>   (braucht osmium-tool)
# Quellen: https://download.geofabrik.de/europe/germany/ (nordrhein-westfalen-latest, niedersachsen-latest)
set -e
cd "$1"
BOX=5.75,50.24,9.60,52.62
FILTER=(
	a/landuse=forest,residential,commercial,retail,industrial,harbour,quarry,meadow,grass
	a/natural=wood,water,heath,grassland,scrub,wetland a/waterway=riverbank
	w/highway=motorway,trunk,primary w/railway=rail w/waterway=river,canal
	n/place=city,town,village nwr/aeroway=aerodrome,runway n/power=generator
	nwr/man_made=cooling_tower,chimney n/natural=peak
	r/admin_level=4 r/name=Hermannsweg
)
for f in nrw nds; do
	(osmium extract --overwrite -s smart -b $BOX $f.osm.pbf -o $f.box.pbf 2>/dev/null
	osmium tags-filter --overwrite $f.box.pbf "${FILTER[@]}" -o $f.sel.pbf 2>/dev/null) &
done
wait
osmium merge --overwrite nrw.sel.pbf nds.sel.pbf -o sel.pbf
layer() { # Name, Geometrie, Filter ...
	local n="$1" g="$2"; shift 2
	osmium tags-filter --overwrite sel.pbf "$@" -o "l_$n.pbf" 2>/dev/null
	osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types="$g" "l_$n.pbf" -o "$n.geojsonl" 2>/dev/null
	echo "$n $(wc -l < "$n.geojsonl")"
}
layer forest polygon a/landuse=forest a/natural=wood &
layer water polygon a/natural=water a/waterway=riverbank &
layer urban polygon a/landuse=residential,commercial,retail &
layer industry polygon a/landuse=industrial,harbour,quarry &
layer grass polygon a/landuse=meadow,grass a/natural=heath,grassland,scrub,wetland &
wait
layer roads linestring w/highway=motorway,trunk,primary &
layer rails linestring w/railway=rail &
layer rivers linestring w/waterway=river,canal &
layer places point n/place=city,town,village &
layer aero point,linestring,polygon nwr/aeroway=aerodrome,runway &
layer wind point n/power=generator &
layer towers point,polygon nwr/man_made=cooling_tower,chimney &
layer peaks point n/natural=peak &
wait
osmium tags-filter --overwrite sel.pbf r/name=Hermannsweg -o l_kamm.pbf 2>/dev/null
osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types=linestring -u type_id --add-unique-id=type_id l_kamm.pbf -o kamm.geojsonl 2>/dev/null || osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types=linestring l_kamm.pbf -o kamm.geojsonl
osmium tags-filter --overwrite sel.pbf r/admin_level=4 -o l_grenze.pbf 2>/dev/null
osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types=polygon l_grenze.pbf -o grenze.geojsonl
wc -l kamm.geojsonl grenze.geojsonl

# ---- Wegpunkte und Bauwerke (für 3_places.py)
for f in nrw nds; do
	(osmium tags-filter --overwrite $f.box.pbf nwr/historic=castle,ruins,monastery,fort,monument,manor,tower,windmill,watermill \
		nwr/tourism=attraction,viewpoint,theme_park,zoo nwr/man_made=tower,water_tower,windmill,lighthouse,communications_tower,mast,obelisk,spoil_heap,bridge \
		nwr/building=church,cathedral,chapel,monastery,castle,stadium,tower,windmill nwr/leisure=stadium,nature_reserve n/place=village,hamlet,suburb \
		nwr/power=plant nwr/waterway=dam wr/natural=water,wood wr/landuse=forest,reservoir,quarry,landfill n/natural=peak \
		n/highway=motorway_junction nwr/railway=station nwr/bridge:structure -o $f.poi.pbf 2>/dev/null
	osmium tags-filter --overwrite $f.box.pbf a/building -o $f.bld.pbf 2>/dev/null
	osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types=polygon $f.bld.pbf -o $f.bld.geojsonl 2>/dev/null) &
done
wait
osmium merge --overwrite nrw.poi.pbf nds.poi.pbf -o poi.pbf
osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types=point,polygon poi.pbf -o poi.geojsonl 2>/dev/null
wc -l poi.geojsonl nrw.bld.geojsonl nds.bld.geojsonl

# ---- Freileitungen (für 5_power.py)
for f in nrw nds; do
	osmium tags-filter --overwrite $f.box.pbf w/power=line -o $f.power.pbf 2>/dev/null &
done
wait
osmium merge --overwrite nrw.power.pbf nds.power.pbf -o power.pbf
osmium export --overwrite -f geojsonseq -x print_record_separator=false --geometry-types=linestring power.pbf -o power.geojsonl 2>/dev/null
wc -l power.geojsonl
