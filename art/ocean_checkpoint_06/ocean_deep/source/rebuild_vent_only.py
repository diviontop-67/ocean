from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_majestic_landmarks import export,vent
for lod in (False,True):export('Habitat_ThermalChimneyGarden_A',lod,vent)
