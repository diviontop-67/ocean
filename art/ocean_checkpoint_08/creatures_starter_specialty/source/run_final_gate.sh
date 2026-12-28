#!/bin/bash
set -euo pipefail
D=ocean_art_work/creatures_starter_specialty
for pair in 'PEAPUFFER Fish_PeaPuffer_A' 'BUTTERFLYFISH Fish_FreshwaterButterflyfish_A' 'PENCILFISH Fish_DwarfPencilfish_A' 'PEACOCKGUDGEON Fish_PeacockGudgeon_A' 'SPARKLINGGOURAMI Fish_SparklingGourami_A' 'BLACKSKIRTTETRA Fish_BlackSkirtTetra_A'; do
 read -r sp key <<< "$pair"
 # For exact new refits, repeat all actual independent imports. Puffer
 # already verified and visually delivered, no duplicate image or rendering.
 if [[ "$sp" != PEAPUFFER ]]; then
  blender -b -t 2 --python-exit-code 9 --python "$D/source/verify_creatures.py" -- --species "$sp" > "$D/reports/final_${sp}_skin.log" 2>&1
  blender -b -t 2 --python-exit-code 9 --python "$D/source/verify_eye_topology.py" -- --key "$key" > "$D/reports/final_${sp}_eye.log" 2>&1
 fi
 blender -b -t 2 --python-exit-code 9 --python "$D/source/verify_native_motion.py" -- --species "$sp" > "$D/reports/final_${sp}_motion.log" 2>&1
 if [[ "$sp" != PEAPUFFER ]];then
  blender -b -t 2 --python-exit-code 9 --python "$D/source/render_frozen.py" -- "$sp" > "$D/reports/final_${sp}_render.log" 2>&1
 fi
 echo "FINAL_SPECIES_PASS $sp $key"
done
./ocean_tools/lune run "$D/source/verify_guppy_visual_envelope.luau"
