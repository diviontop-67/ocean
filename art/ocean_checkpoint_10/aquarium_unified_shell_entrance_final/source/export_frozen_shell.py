"""Export verified visually accepted exact existing master, without resaving
or changing its bytes. Separately neutral raw pieces and one assembled
inspection-only derivative."""
import bpy,sys,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
T=sys.argv[sys.argv.index('--')+1];SUF='_LOD1'if T=='LOD1'else ''
p=ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_MODEL_LEDGER.json');d=json.loads(p.read_text());assert d['Tier']==T and d['ExactLayoutSHA256']==sha(LAYOUT_PATH) and d['ExactPaidCatalogueSHA256']==sha(PIECES_PATH)
master=ROOT/d['MasterBlend'];assert sha(master)==d['MasterBlendSHA256'];bpy.ops.wm.open_mainfile(filepath=str(master));sc=bpy.context.scene;obs={o.get('PieceId'):o for o in sc.objects if 'PieceId' in o};assert set(obs)==set(d['Rows'])==set(OWN)
def exp(path):
 kwargs=dict(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True);props=bpy.ops.export_scene.gltf.get_rna_type().properties;bpy.ops.export_scene.gltf(**{k:v for k,v in kwargs.items() if k in props.keys()})
bpy.ops.object.select_all(action='DESELECT')
for o in obs.values():o.select_set(True)
ass=ROOT/'delivery'/('UnifiedModernAquariumShell_AssemblyProofOnly'+SUF+'.glb');exp(ass);d['AssemblyProofOnly']={'RelativeRawPath':str(ass.relative_to(ROOT)),'RawSHA256':sha(ass),'RawBytes':ass.stat().st_size,'ProofOnlyNotPurchaseAsset':True}
for i,(pid,o)in enumerate(sorted(obs.items())):
 rr=d['Rows'][pid];o.data.calc_loop_triangles();assert len(o.data.loop_triangles)==rr['SourceTriangles']<20000;old=o.location.copy();o.location=(0,0,0);bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
 raw=ROOT/'delivery'/'pieces'/T/(rr['AssetKey']+'.glb');raw.parent.mkdir(parents=True,exist_ok=True);exp(raw);o.location=old
 rr.update({'RelativeRawPath':str(raw.relative_to(ROOT)),'RawSHA256':sha(raw),'RawBytes':raw.stat().st_size})
 if (i+1)%50==0:print('Exact frozen shell individual exports',T,i+1,flush=True)
assert sha(master)==d['MasterBlendSHA256'];d['RawPiecesExported']=True;p.write_text(json.dumps(d,indent=2)+'\n')
print('EXPORTED EXACT FROZEN MASTER',T,len(obs),d['MasterBlendSHA256'],sha(p),flush=True)
