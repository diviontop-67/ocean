"""Material-only gallery identity pass on an already visually accepted
exact architectural master. No vertices, topology, transforms, positions,
piece IDs, support dependencies, external appearance or glass alteration.
Separate paid wall cassettes receive subtle per-interior-side color."""
import bpy,sys,json,hashlib,shutil,struct
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
T=sys.argv[sys.argv.index('--')+1]
p=ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_MODEL_LEDGER.json');L=json.loads(p.read_text());assert not L.get('InteriorPaletteApplied') and not L['RawPiecesExported']
BPATH=ROOT/L['MasterBlend'];pre=sha(BPATH);assert pre==L['MasterBlendSHA256']
bpy.ops.wm.open_mainfile(filepath=str(BPATH));sc=bpy.context.scene;obs={o.get('PieceId'):o for o in sc.objects if 'PieceId' in o};assert set(obs)==set(OWN)
def srgb(x):
 x=x/255;return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
def mat(n,hex):
 c=tuple(srgb(int(hex[i:i+2],16))for i in(0,2,4));m=bpy.data.materials.get(n)or bpy.data.materials.new(n);m.use_nodes=True;m.diffuse_color=(*c,1);p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=.64;p.inputs['Metallic'].default_value=0;return m
# Subtle, warm marine-neutrals unify the museum. Greater color reserved for
# one relevant feature wall and a shallow ceramic base accent per gallery.
PAL={
 # Wall main field, ceramic base/structural accent, selected substantial
 # feature panel, and softer paid canopy underside. No uniform white rooms.
 'StarterHall':('E0CEAE','264F6A','3983A0','E6DCCA'),
 'ReefWing':('79B1A7','255F70','287C8E','B6D6CF'),
 'BrineGallery':('9EBCA6','386F64','388B77','CBDCC3'),
 'RiverGallery':('AFC197','A18459','668C65','D9C8AB'),
 'DeepDome':('778FA8','55486E','3E4F78','9CB3CA'),
 'ApexHall':('668FA9','258CA4','234F71','A2BFD1')}
materials={(r,k):mat('MuseumInterior_'+r+'_'+k,c)for r,colors in PAL.items()for k,c in zip(('Wall','Base','Feature','Ceiling'),colors)}
gold=mat('MuseumInterior_BrineGallery_FeatureBaseGold','C1A25E')
by={w['Id']:w for w in W}
# Pick one physical prominent long wall section by actual gallery position,
# avoiding any assumption that a label implies ownership/access.
sources={'StarterHall':('MidWall1','MidWall2'),'ReefWing':('FrontWest0','FrontWest1'),'BrineGallery':('FrontEast0','FrontEast1'),'RiverGallery':('RearWest0',),'DeepDome':('RearEast0',),'ApexHall':('NorthExterior0',)}
feature={}
for r,ss in sources.items():
 cand=[w for w in W if r in w['RoomIds'] and w['SourceWall']in ss and OWN[w['PurchaseIds'][-1]]['Category']=='IndividualOpaqueWallPanel']
 assert cand,r;feature[r]=max(cand,key=lambda w:(w['End']-w['Start'],w['Id']))['Id']
def room_at(x,z):
 a=[]
 for r,w in J['Rooms'].items():
  q,b,c,d=w['Rect']
  if q+1e-6<x<c-1e-6 and b+1e-6<z<d-1e-6:a.append(r)
 assert len(a)<=1,(x,z,a);return a[0]if a else None
def side_room(s,sign):
 f=s['WallCenter'];u=(s['Start']+s['End'])/2
 return room_at(u,f+sign*.65)if s['Axis']=='h'else room_at(f+sign*.65,u)
# Actual geometry/content fingerprints, independent from material colors.
def geom(o):
 o.data.calc_loop_triangles()
 vals=[tuple(float(q)for q in v.co)for v in o.data.vertices]
 fs=[tuple(p.vertices)for p in o.data.polygons]
 T0=[float(v)for row in o.matrix_world for v in row]
 return hashlib.sha256(repr((vals,fs,T0,len(o.data.loop_triangles))).encode()).hexdigest()
G={k:geom(o)for k,o in obs.items()};oldmaterial={};roofExterior={};counts={};ceilingCounts={};changed=0
for pid,o in obs.items():
 row=L['Rows'][pid]
 if row['Category'] in ('RoofCladdingSection','OverheadFrameSection'):
  room=row['RoomIds'][0]
  for poly in o.data.polygons:
   n=o.matrix_world.to_3x3()@poly.normal
   original=o.data.materials[poly.material_index].name
   # Only the actual inward/underside surfaces of already bought roof
   # clad and welded frame. External crown/ribs/skylight remain identical,
   # and no extra purchased or free light part is created.
   if n.z>-.72:roofExterior[(pid,poly.index)]=original;continue
   if original in ('MuseumPanoramaGlass','MuseumSkylightBlueGlass','MuseumPortalGlass'):roofExterior[(pid,poly.index)]=original;continue
   m=materials[room,'Ceiling'if row['Category']=='RoofCladdingSection'else'Base']
   if m.name not in o.data.materials:o.data.materials.append(m)
   poly.material_index=o.data.materials.find(m.name);changed+=1;counts[room]=counts.get(room,0)+1;ceilingCounts[room]=ceilingCounts.get(room,0)+1
  row['ActualMaterials']=sorted({o.data.materials[poly.material_index].name for poly in o.data.polygons});continue
 if row['Category'] not in ('IndividualOpaqueWallPanel','IndividualExteriorGlassPanel'):continue
 s=by[row['WallSpanId']]
 sides={q:side_room(s,q)for q in (-1,1)}
 for poly in o.data.polygons:
  # Determine actual outward normal in Roblox plot coordinates. No changes
  # to edge/end faces, exterior camera-facing surfaces, or transparent glass.
  n=o.matrix_world.to_3x3()@poly.normal;nn=(n.x,n.z,-n.y);component=nn[2]if s['Axis']=='h'else nn[0]
  original=o.data.materials[poly.material_index].name
  key=(pid,poly.index);oldmaterial[key]=original
  if abs(component)<.80:continue
  sign=1 if component>0 else -1;r=sides[sign]
  if r is None or original in ('MuseumPanoramaGlass','MuseumSkylightBlueGlass','MuseumPortalGlass'):continue
  y=sum((o.matrix_world@o.data.vertices[i].co).z for i in poly.vertices)/len(poly.vertices)
  f=feature.get(r)==s['Id']
  if original in ('MuseumOceanNavy','MuseumRecessedOcean','MuseumAquaRibbon') or (s['Exterior']and y<4.5):
   m=gold if r=='BrineGallery'and f and y<.62 else materials[r,'Base']
  else:m=materials[r,'Feature'if f else'Wall']
  if m.name not in o.data.materials:o.data.materials.append(m)
  new=o.data.materials.find(m.name);assert new>=0
  poly.material_index=new;changed+=1;counts[r]=counts.get(r,0)+1
 # Actual material usage, geometry unchanged.
 row['ActualMaterials']=sorted({o.data.materials[poly.material_index].name for poly in o.data.polygons})
# Explicit final exterior-facing and all clear glass material identities
# unchanged (including external panel side normal direction), not merely
# unchanged polygon vertex count. Full source shape fingerprint equality.
checks=0
for (pid,i),old in oldmaterial.items():
 o=obs[pid];poly=o.data.polygons[i];n=o.matrix_world.to_3x3()@poly.normal;s=by[L['Rows'][pid]['WallSpanId']];comp=(-n.y if s['Axis']=='h'else n.x);r=side_room(s,1 if comp>0 else -1)if abs(comp)>=.80 else None
 cur=o.data.materials[poly.material_index].name
 if r is None or old in ('MuseumPanoramaGlass','MuseumSkylightBlueGlass','MuseumPortalGlass'):assert cur==old,(pid,i,old,cur);checks+=1
for (pid,i),old in roofExterior.items():
 o=obs[pid];assert o.data.materials[o.data.polygons[i].material_index].name==old,(pid,i,'exterior roof mutation');checks+=1
assert all(geom(o)==G[k]for k,o in obs.items())
assert set(counts)==set(PAL)==set(ceilingCounts) and changed>0
backup=ROOT/'historical_exterior_review';backup.mkdir(exist_ok=True);shutil.copy2(BPATH,backup/BPATH.name)
bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(BPATH))
post=sha(BPATH);assert post!=pre
proof={'Tier':T,'BeforePaletteMasterSHA256':pre,'ActualAfterPaletteMasterSHA256':post,'All327MeshGeometryTopologyAndPlacementUnchanged':len(G),'ActualGeometryFingerprints':G,'ActualExternalAndGlassMaterialIdentityChecks':checks,'ActualChangedInteriorFacingFaces':changed,'ChangedFacesByRoom':counts,'ActualInteriorCeilingSurfaceChangesByRoom':ceilingCounts,'FeatureWallExistingPaidIds':{r:k+':WallPanel'for r,k in feature.items()},'NoNewPurchaseIDsOrDependencies':True,'NativeVerified':False}
q=ROOT/'reports'/('INTERIOR_MATERIAL_ONLY_'+T+'_PROOF.json');q.write_text(json.dumps(proof,indent=2)+'\n')
L['MasterBlendSHA256']=post;L['BeforeInteriorPaletteMasterSHA256']=pre;L['InteriorPaletteApplied']=True;L['InteriorPaletteMaterialOnlyProofSHA256']=sha(q);p.write_text(json.dumps(L,indent=2)+'\n');print('ACTUAL MATERIAL-ONLY INTERIOR',T,changed,counts,'unchanged',checks,len(G),post,'features',feature,flush=True)
