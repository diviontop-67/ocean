"""Actual remaining unified gallery floor pieces, independently paid exact 884 plan IDs.
Existing 30 Starter Hall placements and mesh bytes preserved. Blender X,-Z,Y.
No game runtime, physics, pricing, native activation or new purchase IDs.
"""
from pathlib import Path
import bpy,math,json,hashlib,re
P=Path(__file__).resolve().parents[1];ART=P.parent
KIT=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
PLAN=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'
PRE=ART/'aquarium_starter_floor_kit/reports/STARTER_FLOOR_ART_BINDING_CANDIDATE.json'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(KIT)=='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'
raw=json.loads(KIT.read_text());old=json.loads(PRE.read_text())
assert raw['TotalPlannedPaidPieces']==884 and len(old['Pieces'])==30
rows=[r for k,r in sorted(raw['PieceRows'].items()) if r['Category']in('FoundationSlab','IndividualFloorTile')]
assert len(rows)==160
PALETTE={'Limestone':'#D9DACE','LimestoneRim':'#C9CFC8','FoundationEdge':'#B6C2BD','FoundationSkirt':'#A7B8B6','Cream':'#E3E5DB','Ivory':'#E9E9DF','Pearl':'#DCE1D8','Joint':'#B9C4C3','OceanBlue':'#2A7FA9','OceanDeep':'#296485','SeaMist':'#D0DBD9','BlueFog':'#CBD7D8','SandPearl':'#E3DFC7','RiverTeal':'#3F9397','DeepBlue':'#376C96','ApexGold':'#B39A67'}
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

def foundation(key,low,w,d):
 q=Mesh();rim=.075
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

def tile(key,low,w,d,color,stripes):
    hw,hd=w*.5,d*.5;q=Mesh();edge=.018 if not low else .021
    xs={-hw,-hw+edge,hw-edge,hw};zs={-hd,-hd+edge,hd-edge,hd}
    # Real physically continuous flat slab top .10. Stripe faces are integral,
    # no other visible paid object or raised/unsafe ledge.
    bands=[]
    for axis,local,half,mat in stripes:
        a,b=max((-hw if axis=='x' else -hd)+edge,local-half),min((hw if axis=='x' else hd)-edge,local+half)
        if b-a<1e-6:continue
        (xs if axis=='x'else zs).update([a,b]);bands.append((axis,a,b,mat))
    xs=sorted(xs);zs=sorted(zs)
    for xa,xb in zip(xs,xs[1:]):
     for za,zb in zip(zs,zs[1:]):
        x,z=(xa+xb)*.5,(za+zb)*.5;mat=color
        if abs(x)>hw-edge or abs(z)>hd-edge:mat='Joint'
        else:
            for axis,a,b,k in bands:
                if a<=(x if axis=='x'else z)<=b:mat=k
        q.top(xa,xb,za,zb,lambda x,z:.10,mat)
        q.face([(xa,.04,za),(xb,.04,za),(xb,.04,zb),(xa,.04,zb)],'FoundationSkirt')
    for x in(-hw,hw):
      for za,zb in zip(zs,zs[1:]):
        f=[(x,.04,za),(x,.10,za),(x,.10,zb),(x,.04,zb)];q.face(f if x==hw else f[::-1],'Joint')
    for z in(-hd,hd):
      for xa,xb in zip(xs,xs[1:]):
        f=[(xa,.04,z),(xa,.10,z),(xb,.10,z),(xb,.04,z)];q.face(f if z==-hd else f[::-1],'Joint')
    return q.finish(key,w,d)
# Inlaid bands guided by actual dry-route geometry, not standalone arrows or
# route authority. Room-specific calm palette and small, thin flush accent.
ROOMS={
 'ReefWing':(('SandPearl','Ivory','Cream'),[('x',-16.45,.10,'OceanBlue'),('z',-19.50,.075,'OceanDeep')]),
 'BrineGallery':(('Pearl','SeaMist','Cream'),[('x',16.45,.10,'OceanBlue'),('z',-19.50,.075,'OceanDeep')]),
 'RiverGallery':(('Ivory','Cream','SeaMist'),[('x',-14.15,.10,'RiverTeal'),('z',31.35,.075,'RiverTeal')]),
 'DeepDome':(('Pearl','BlueFog','SeaMist'),[('x',13.35,.10,'DeepBlue'),('z',31.35,.075,'DeepBlue')]),
 'ApexHall':(('Ivory','Cream','Pearl'),[('x',-1.68,.085,'ApexGold'),('x',1.68,.085,'ApexGold'),('z',31.30,.085,'OceanDeep')]),
}
def cleaned():
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    for m in list(bpy.data.meshes):
        if m.users==0:bpy.data.meshes.remove(m)
def key_for(row):
    r=row['PlacementPlan']['RectXZ'];w=round(r[2]-r[0],9);d=round(r[3]-r[1],9);cx=(r[0]+r[2])*.5;cz=(r[1]+r[3])*.5;room=row['RoomIds'][0]
    if row['Category']=='FoundationSlab':
        spec={'Kind':'Foundation','Width':w,'Depth':d}
        label='GalleryFoundation'
    else:
        m=re.search(r'Bay:(\d+)_(\d+):FloorTile:(\d+)$',row['PieceId']);a,b,c=map(int,m.groups())
        colors,bands=ROOMS[room];color=colors[(a+2*b+c)%3]
        local=[]
        for axis,world,half,k in bands:
            offset=world-(cx if axis=='x'else cz);halfwidth=(w if axis=='x'else d)*.5
            if offset-half<halfwidth-.018 and offset+half>-halfwidth+.018:
                local.append([axis,round(offset,7),half,k])
        spec={'Kind':'Tile','Width':w,'Depth':d,'Color':color,'Stripes':local}
        label='GalleryTile'
    digest=hashlib.sha256(json.dumps(spec,sort_keys=True,separators=(',',':')).encode()).hexdigest()[:12]
    return label+'_'+digest,spec
def run():
    init_materials();specs={};new=[];old_by={r['PieceId']:r for r in old['Pieces']}
    old_files={}
    for key,r in old['RawMeshes'].items():
        f=PRE.parents[1]/r['Path'];assert sha(f)==r['SHA256'];old_files[key]={**r,'Path':'../aquarium_starter_floor_kit/'+r['Path'],'HistoricalReused':True}
    for row in rows:
        if row['PieceId'] in old_by:
            exact=old_by[row['PieceId']]
            assert exact['RectXZ']==row['PlacementPlan']['RectXZ'] and exact['RequiresAll']==row['RequiresAll']
            continue
        key,spec=key_for(row);specs[key]=spec
        rect=row['PlacementPlan']['RectXZ'];cx,cz=(rect[0]+rect[2])*.5,(rect[1]+rect[3])*.5
        new.append({'PieceId':row['PieceId'],'Category':row['Category'],'RoomId':row['RoomIds'][0],'RectXZ':rect,'RequiresAll':row['RequiresAll'],
            'PlacementPlotLocalXYZ':[cx,0,cz],'YawDegrees':0,'Scale':1.0,'PieceOriginConvention':'Center exact XZ rect; plot floor Y=0; Blender X,-Z,Y',
            'NearAssetKey':key,'LOD1AssetKey':key+'_LOD1','ActualNativeAssetId':None,'PriceCoins':None})
    assert len(new)==130 and len(old_by)==30
    files={}
    for key,spec in sorted(specs.items()):
        for low in (False,True):
            name=key+('_LOD1' if low else '');cleaned()
            w,d=spec['Width'],spec['Depth']
            obj=foundation(name,low,w,d) if spec['Kind']=='Foundation' else tile(name,low,w,d,spec['Color'],spec['Stripes'])
            bpy.context.view_layer.update();obj.select_set(True);bpy.context.view_layer.objects.active=obj
            if not low:
                bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(P/'models'/f'{key}.blend'),compress=True)
            f=P/'models'/f'{name}.glb';bpy.ops.export_scene.gltf(filepath=str(f),export_format='GLB',use_selection=True,export_apply=True,export_texcoords=True,export_normals=True,export_materials='EXPORT')
            obj.data.calc_loop_triangles();files[name]={'AssetKey':name,'Path':str(f.relative_to(P)),'SHA256':sha(f),'Bytes':f.stat().st_size,
                'AuthorTriangles':len(obj.data.loop_triangles),'Vertices':len(obj.data.vertices),'Materials':[m.name for m in obj.data.materials],'NativeAssetId':None,'TemplateSpec':spec}
    for r in new:
        r['NearSHA256']=files[r['NearAssetKey']]['SHA256'];r['LOD1SHA256']=files[r['LOD1AssetKey']]['SHA256']
    oldrows=[{**x,'HistoricalReused':True} for x in old['Pieces']]
    manifest={'Schema':'TempestTideUnifiedFloorArtCandidateV1','SourceOnly':True,'NativeVerified':False,'AllVisiblePiecesRemainSeparatelyPaid':True,
        'KitSHA256':sha(KIT),'LayoutSHA256':sha(PLAN),'PriorStarterBindingSHA256':sha(PRE),'PriorStarterArtUnmodified':True,
        'TotalPaidFloorPlacements':len(new)+len(oldrows),'NewPlacements':len(new),'ReusedPlacements':len(oldrows),'FoundationCount':32,'IndividualFloorTileCount':128,
        'NewReusableTemplateFamilies':len(specs),'RawMeshes':{**old_files,**files},'Pieces':sorted(oldrows+new,key=lambda x:x['PieceId'])}
    (P/'reports'/'UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print('UNIFIED FLOOR actual',len(new),len(specs),'new templates',len(oldrows),'old exact',flush=True)
if __name__=='__main__':run()
