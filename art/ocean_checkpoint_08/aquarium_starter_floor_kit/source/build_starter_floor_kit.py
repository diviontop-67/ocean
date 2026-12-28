"""Original modular modern Aquarium Starter Hall slab and individual floor panels.
Each physical purchased PieceId gets its own exact placement; actual repeated
geometry is instanced from verified reusable GLBs. Blender +X=Roblox +X,
Blender +Y=Roblox -Z, Blender +Z=Roblox +Y. No game source/native changes.
"""
from pathlib import Path
import bpy, math, json, hashlib
from mathutils import Vector
P=Path(__file__).resolve().parents[1];ART=P.parent
KIT=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
PLAN=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
raw=json.loads(KIT.read_text());rows=[r for k,r in sorted(raw['PieceRows'].items())if k.startswith('StarterHall:Bay:')and r['Category']in('FoundationSlab','IndividualFloorTile')]
geom=[{k:r[k]for k in ('PieceId','Category','PlacementPlan')}for r in rows]
geometry_digest=hashlib.sha256(json.dumps(geom,sort_keys=True,separators=(',',':')).encode()).hexdigest()
assert len(rows)==30 and geometry_digest=='40fad62aa232d5e58f08c556528665a74cbe319a121e9b19e9133555a21e9ce7',('owned floor source geometry changed',geometry_digest)
# Genuine solid-color matte architectural materials; no photoreal or tiled PBR.
PALETTE={'Limestone':'#D9DACE','LimestoneRim':'#C9CFC8','FoundationEdge':'#B6C2BD','FoundationSkirt':'#A7B8B6','Cream':'#E3E5DB','Ivory':'#E9E9DF','Pearl':'#DCE1D8','Joint':'#B9C4C3','OceanBlue':'#2A7FA9','OceanDeep':'#296485'}
M={}
def srgb(h):
 vals=[int(h[i:i+2],16)/255 for i in (1,3,5)];return tuple(v/12.92 if v<=.04045 else((v+.055)/1.055)**2.4 for v in vals)
def init_materials():
 for k,hex0 in PALETTE.items():
  m=bpy.data.materials.get('MarineFloor_'+k)or bpy.data.materials.new('MarineFloor_'+k);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*srgb(hex0),1);b.inputs['Roughness'].default_value=.70 if k not in('OceanBlue','OceanDeep')else .63;b.inputs['Metallic'].default_value=0;m.diffuse_color=(*srgb(hex0),1);M[k]=m
class Mesh:
 def __init__(self):self.v=[];self.f=[];self.ms=[];self.lookup={}
 def face(self,pts,material):
  # Input is exact Roblox local XYZ. Quantize only key lookup, not faces.
  idxs=[]
  for x,y,z in pts:
   v=(float(x),float(-z),float(y));k=tuple(round(q,8)for q in v)
   if k not in self.lookup:self.lookup[k]=len(self.v);self.v.append(v)
   idxs.append(self.lookup[k])
  idxs=list(dict.fromkeys(idxs))
  if len(idxs)<3:return
  self.f.append(tuple(idxs));self.ms.append(material)
 def top(self,xa,xb,za,zb,y_fn,m):
  self.face([(xa,y_fn(xa,za),za),(xa,y_fn(xa,zb),zb),(xb,y_fn(xb,zb),zb),(xb,y_fn(xb,za),za)],m)
 def bottom(self,w,d,y):self.face([(-w/2,y,-d/2),(w/2,y,-d/2),(w/2,y,d/2),(-w/2,y,d/2)],'FoundationSkirt')
 def ring(self,w,d,y):return [(-w/2,y,-d/2),(w/2,y,-d/2),(w/2,y,d/2),(-w/2,y,d/2)]
 def side_ring(self,a,b,m):
  assert len(a)==len(b)
  for i in range(len(a)):j=(i+1)%len(a);self.face([a[i],b[i],b[j],a[j]],m)
 def finish(self,key,w,d):
  mesh=bpy.data.meshes.new(key);mesh.from_pydata(self.v,[],self.f);mesh.update();mesh.validate(clean_customdata=False)
  obj=bpy.data.objects.new(key,mesh);bpy.context.collection.objects.link(obj);keys=list(dict.fromkeys(self.ms))
  for k in keys:mesh.materials.append(M[k])
  for poly,k in zip(mesh.polygons,self.ms):poly.material_index=keys.index(k);poly.use_smooth=False
  uv=mesh.uv_layers.new(name='ArchitecturalSurfaceUV')
  for p in mesh.polygons:
   for li in p.loop_indices:
    v=mesh.vertices[mesh.loops[li].vertex_index].co;uv.data[li].uv=(v.x/w+.5,-v.y/d+.5)
  obj['TT_AuthoredVisualOnly']=True;obj['SourceAxis']='RobloxXYZ via Blender X,-Z,Y';obj['GeometryPurpose']='Separate purchasable visible architectural floor component; native collision independent.'
  mesh.calc_loop_triangles();assert len(mesh.loop_triangles)<20000
  return obj

def foundation(key,low):
 w,d=10,14.5;q=Mesh();rim=.075
 xs=[-w/2,w/2]if low else[-w/2,-w/2+rim,w/2-rim,w/2];zs=[-d/2,d/2]if low else[-d/2,-d/2+rim,d/2-rim,d/2]
 # A closed indexed grid: every boundary segment has matching side/bottom
 # vertices. No hidden coplanar T-junction or nonmanifold edge.
 border=[(x,zs[0])for x in xs]+[(xs[-1],z)for z in zs[1:]]+[(x,zs[-1])for x in xs[-2::-1]]+[(xs[0],z)for z in zs[-2:0:-1]]
 def ring(y,sx=1,sz=1):return [(x*sx,y,z*sz)for x,z in border]
 sx,sz=(w-.12)/w,(d-.12)/d;base=ring(-.20,sx,sz)
 for xa,xb in zip(xs,xs[1:]):
  for za,zb in zip(zs,zs[1:]):q.face([(xa*sx,-.20,za*sz),(xb*sx,-.20,za*sz),(xb*sx,-.20,zb*sz),(xa*sx,-.20,zb*sz)],'FoundationSkirt')
 if low:
  a=ring(-.14);b=ring(.04);q.side_ring(base,a,'FoundationSkirt');q.side_ring(a,b,'FoundationEdge')
 else:
  a=ring(-.145);b=ring(-.115);c=ring(-.09);e=ring(.04)
  for l,r,m in ((base,a,'FoundationSkirt'),(a,b,'FoundationEdge'),(b,c,'LimestoneRim'),(c,e,'Limestone')):q.side_ring(l,r,m)
 for ia,(xa,xb)in enumerate(zip(xs,xs[1:])):
  for ib,(za,zb)in enumerate(zip(zs,zs[1:])):q.top(xa,xb,za,zb,lambda x,z:.04,'LimestoneRim'if(not low and(ia in(0,2)or ib in(0,2)))else'Limestone')
 return q.finish(key,w,d)

def tile(key,color,side,threshold,low):
 w,d=5,7.25;hw,hd=w/2,d/2;q=Mesh();edge=.018 if not low else .021
 # A manufactured panel is one purchase. All material joint and ocean-blue
 # direction inlays are flush integral faces, never extra unpaid geometry.
 stripe= -2.05 if side=='Left'else 2.05 if side=='Right'else None
 ramp=.24 if threshold else 0
 def height(x,z):
  if not ramp:return .10
  global_x=x+(-2.5 if side=='Left'else 2.5)
  blend=max(0,min(1,5-abs(global_x)))
  return .10-.06*max(0,min(1,1-(z+hd)/ramp))*blend
 xs={-hw,-hw+edge,hw-edge,hw};zs={-hd,-hd+edge,hd-edge,hd}
 if threshold:
  zs.update([-hd+ramp*i/4 for i in range(1,5)])
  xs.add(-1.5 if side=='Left'else 1.5)
 if stripe is not None:xs.update([stripe-.10,stripe+.10]);
 if stripe is not None and not low:xs.update([stripe-.13,stripe-.10])
 # Integrated entrance accent line across the two central front panels.
 if threshold:zs.update([-hd+.79,-hd+.95]);
 if threshold and not low:zs.add(-hd+.76)
 xs=sorted(xs);zs=sorted(zs)
 for xa,xb in zip(xs,xs[1:]):
  for za,zb in zip(zs,zs[1:]):
   x=(xa+xb)/2;z=(za+zb)/2
   mat=color
   if abs(x)>hw-edge or abs(z)>hd-edge:mat='Joint'
   elif stripe is not None and stripe-.10<=x<=stripe+.10:mat='OceanBlue'
   elif stripe is not None and not low and stripe-.13<=x<stripe-.10:mat='OceanDeep'
   elif threshold and -hd+.79<=z<=-hd+.95:mat='OceanBlue'
   elif threshold and not low and -hd+.76<=z<-hd+.79:mat='OceanDeep'
   q.top(xa,xb,za,zb,height,mat)
 # Solid backing side/bottom. Threshold tapers flush to the underlying
 # .04 foundation at the external boundary; omit only the zero-area front
 # side, because shared bottom/top edge already closes the wedge.
 for xa,xb in zip(xs,xs[1:]):
  for za,zb in zip(zs,zs[1:]):q.face([(xa,.04,za),(xb,.04,za),(xb,.04,zb),(xa,.04,zb)],'FoundationSkirt')
 for x in(-hw,hw):
  for za,zb in zip(zs,zs[1:]):
   f=[(x,.04,za),(x,height(x,za),za),(x,height(x,zb),zb),(x,.04,zb)];q.face(f if x==hw else f[::-1],'Joint')
 for z in(-hd,hd):
  for xa,xb in zip(xs,xs[1:]):
   if max(height(xa,z),height(xb,z))<=.040000001:continue
   f=[(xa,.04,z),(xa,height(xa,z),z),(xb,height(xb,z),z),(xb,.04,z)];q.face(f if z==-hd else f[::-1],'Joint')
 return q.finish(key,w,d)

specs={'StarterFoundation_Slab':('Foundation',None,None,False),'StarterFloorTile_Cream':('Tile','Cream',None,False),'StarterFloorTile_Ivory':('Tile','Ivory',None,False),'StarterFloorTile_Pearl':('Tile','Pearl',None,False),'StarterFloorTile_SpineLeft':('Tile','Cream','Left',False),'StarterFloorTile_SpineRight':('Tile','Cream','Right',False),'StarterFloorTile_EntryLeft':('Tile','Cream','Left',True),'StarterFloorTile_EntryRight':('Tile','Cream','Right',True)}

def clean():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for o in list(bpy.data.meshes):
  if o.users==0:bpy.data.meshes.remove(o)

def model_key(row):
 r=row['PlacementPlan']['RectXZ'];x=(r[0]+r[2])/2;z=(r[1]+r[3])/2
 if row['Category']=='FoundationSlab':return 'StarterFoundation_Slab'
 if -5<x<5:
  side='Left'if x<0 else'Right';return 'StarterFloorTile_'+('Entry'if abs(r[1]+34)<1e-6 else 'Spine')+side
 i=round((r[0]+15)/5);j=round((r[1]+34)/7.25);return 'StarterFloorTile_'+['Cream','Ivory','Pearl','Cream'][(i+2*j)%4]

def write():
 init_materials();files={}
 for key,(kind,color,side,threshold)in specs.items():
  for lod in (False,True):
   name=key+('_LOD1'if lod else'');clean();obj=foundation(name,lod)if kind=='Foundation'else tile(name,color,side,threshold,lod)
   bpy.context.view_layer.update();obj.select_set(True);bpy.context.view_layer.objects.active=obj
   if not lod:
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(P/'models'/f'{key}.blend'))
   f=P/'models'/f'{name}.glb';bpy.ops.export_scene.gltf(filepath=str(f),export_format='GLB',use_selection=True,export_apply=True,export_texcoords=True,export_normals=True,export_materials='EXPORT')
   obj.data.calc_loop_triangles();file_row={'AssetKey':name,'Path':str(f.relative_to(P)),'SHA256':sha(f),'Bytes':f.stat().st_size,'AuthorTriangles':len(obj.data.loop_triangles),'Vertices':len(obj.data.vertices),'Materials':[m.name for m in obj.data.materials],'NativeAssetId':None}
   files[name]=file_row;print('ASSET',name,file_row['AuthorTriangles'],file_row['Bytes'],flush=True)
 placements=[]
 for row in rows:
  rect=row['PlacementPlan']['RectXZ'];cx,cz=(rect[0]+rect[2])/2,(rect[1]+rect[3])/2;key=model_key(row);threshold='Entry'in key
  r={'PieceId':row['PieceId'],'Category':row['Category'],'RequiresAll':row['RequiresAll'],'RoomId':'StarterHall','RectXZ':rect,'PlacementPlotLocalXYZ':[cx,0,cz],'YawDegrees':0,'Scale':1.0,'PieceOriginConvention':'Center of exact XZ panel, plot floor Y=0; no recenter by bounds. Blender X,-Z,Y','NearAssetKey':key,'LOD1AssetKey':key+'_LOD1','NearSHA256':files[key]['SHA256'],'LOD1SHA256':files[key+'_LOD1']['SHA256'],'IntegralThresholdRamp':{'WorldPlotZ':[-34,-33.76],'TopY':[.04,.10],'FullSlopeThroughDoorAbsolutePlotXMax':4,'LateralBlendToCoplanarAtAbsolutePlotX':5}if threshold else None,'ActualNativeAssetId':None,'PriceCoins':None}
  placements.append(r)
 summary={'Schema':'TempestTideStarterVisibleFloorKitV1','Status':'Original actual source art; separate planned paid PieceIds; no runtime/native activation or prices','ExactPlanSHA256AtAuthorTime':sha(PLAN),'ExactPurchaseKitSHA256AtAuthorTime':sha(KIT),'ExactAssignedGeometrySHA256':geometry_digest,'UniqueReusableTemplateFamilies':len(specs),'ExactPaidPieceCount':len(placements),'FoundationPieceCount':6,'IndividualTilePieceCount':24,'Palette':PALETTE,'RawMeshes':files,'Pieces':placements}
 (P/'reports'/'STARTER_FLOOR_ART_BINDING_CANDIDATE.json').write_text(json.dumps(summary,indent=2)+'\n');print('AUTHORED',len(placements),'individual paid pieces',len(specs),'reusable near/far asset families',flush=True)
if __name__=='__main__':write()
