"""Exact private art handoff, no deployed source edits."""
from pathlib import Path
import json,hashlib
OUT=Path(__file__).resolve().parent.parent;DEL=OUT/'delivery'
ITEMS=['BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'];SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def lua(x):
 if x is None:return 'nil'
 if isinstance(x,bool):return str(x).lower()
 if isinstance(x,str):return json.dumps(x,ensure_ascii=True)
 if isinstance(x,(float,int)):return format(x,'.9g')
 if isinstance(x,list):return '{'+','.join(lua(v)for v in x)+'}'
 if isinstance(x,dict):return '{'+','.join('['+lua(k)+']='+lua(v)for k,v in x.items()if v is not None)+'}'
 raise TypeError(type(x))
docs={};packet={'scope':'Inert original decorative fantasy game visual skins, exact existing keys and cosmetic marker identities, no actual weapon mechanics/gameplay/publish','style':'STYLIZED_SOLID_NO_TEXTURE_IMAGES','nativePublished':False,'actualAssetIds':None,'selectedFleet':'Exact final stylized fleet revision','items':{}}
for item in ITEMS:
 base=DEL/item;data=json.loads((base/(item+'_manifest.json')).read_text());proof=json.loads((base/(item+'_verification.json')).read_text());lod=json.loads((base/(item+'_LOD1_verification.json')).read_text())
 assert proof['status']==lod['status']=='PASS';assert data['cosmeticOnly']and proof['textureMaps']==lod['textureMaps']==0
 nodes=data['rigNodes'];samples=data['animationSamples30Hz'];animated=set(samples)
 def affected(n):
  seen=set()
  while n is not None:
   assert n not in seen;seen.add(n)
   if n in animated:return True
   n=nodes[n]['parent']
  return False
 leaves={n for n,v in nodes.items()if v['kind']=='MESH'and affected(n)};required=set(leaves)|{'ModuleRoot','MountOrigin','EffectOrigin','Muzzle','VisualPulsePivot','StatusLens'}
 for n in list(required):
  while nodes[n]['parent']:
   n=nodes[n]['parent'];required.add(n)
 docs[item]={'Nodes':{n:{'Parent':nodes[n]['parent'],'Local':nodes[n]['parentLocalCFrame'],'IdleRoot':nodes[n]['rootCFrame'],'Leaf':n in leaves,'Samples':samples.get(n)}for n in sorted(required)},'Meshes':{n:{'IdleRoot':v['rootCFrame'],'Bounds':v['meshBoundsLocalRuntime']}for n,v in nodes.items()if v['kind']=='MESH'},'Source':item+'_manifest.json','LeafCount':len(leaves),'SampleCount':36,'FPS':30,'EffectOrigin':data['effectOriginRuntime']}
 names=[item+'.glb',item+'_LOD1.glb',item+'_Game.blend',item+'_LOD1.blend',item+'_Master.blend',item+'_manifest.json',item+'_LOD1_manifest.json',item+'_verification.json',item+'_LOD1_verification.json']
 packet['items'][item]={'exactNativeTemplatePath':'ReplicatedStorage.TempestTide.V12.Templates.Modules.'+item,'assetId':None,'style':'Original stylized solid colors and decorative soft highlights only','gameProof':proof,'lodProof':lod,'freshGameReimport':json.loads((base/(item+'_reimport.json')).read_text()),'freshLodReimport':json.loads((base/(item+'_LOD1_reimport.json')).read_text()),'sourceFiles':{n:{'sha256':SHA(base/n),'bytes':(base/n).stat().st_size}for n in names}}
for mode in('game','lod'):
 p=DEL/('Actual_Equipment_Fit_AllRanks_'+mode+'.json');proof=json.loads(p.read_text());assert all(r['pass']for r in proof['frames'].values())
 packet['fitActual_'+mode]={'proof':str(p.name),'sha256':SHA(p),'frames':{f:{k:r[k]for k in('actualFleetPoseCount','moduleVsStaticComparisons','moduleVsMovingComparisons','modulePairComparisons','minimumActualPairAabbGapStuds','legalPairCountsByRank','legalPairs','pass')}for f,r in proof['frames'].items()}}
(DEL/'SubmarineModuleRigManifest_CANDIDATE_REVIEW_ONLY.luau').write_text('--!nonstrict\n-- Review only: exact new measured inert fantasy decorative art. Native asset ID validation/import still required.\nreturn '+lua(docs)+'\n')
(DEL/'equipment_stylized_integration_manifest.json').write_text(json.dumps(packet,indent=2))
print('Final packet',SHA(DEL/'equipment_stylized_integration_manifest.json'))
