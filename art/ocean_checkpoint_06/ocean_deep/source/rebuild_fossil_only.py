from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_majestic_landmarks import export,fossil
for lod in (False,True):export('Landmark_LeviathanFossilVault_A',lod,fossil)
