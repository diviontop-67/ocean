import bpy,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_creatures import ROOT,SPEC,render
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
for name in (args[0].split(',')if args else list(SPEC)):
 s=SPEC[name];p=ROOT/'models'/s['key'];bpy.ops.wm.open_mainfile(filepath=str(p/(s['key']+'.blend')))
 arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
 render(s,arm,[],p/(s['key']+'_Beauty.png'))
