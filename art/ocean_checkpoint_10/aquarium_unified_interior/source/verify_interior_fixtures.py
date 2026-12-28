"""Fresh actual source/GLB fixture proof and exact planned roof/dry fit; not native Studio."""
import bpy,json,struct,hashlib,math
from pathlib import Path
from mathutils import Vector,kdtree
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];A=P.parent
B=P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json'
data=json.loads(B.read_text())
K=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json';L=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'
kit=json.loads(K.read_text());plan=json.loads(L.read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
count=0
def ck(ok,msg):
 global count;count+=1
 assert ok,msg
def s(t):t=max(0,min(1,t));return t*t*(3-2*t)
def h(x,z):
 v=s((z+34)/29);q=s((z+5)/41)
 return 11.55+1.25*v+.15*q+(4.7+5.35*v-.40*q)*max(0,1-(abs(x)/34)**1.7)**1.22
def connected(leaves,root='PressureHull'):
    names=sorted(leaves);edges={x:[] for x in names};contacts=[]
    def close(a,b):
        return all(a['B'][0][i] <= b['B'][1][i]+.012 and b['B'][0][i]<=a['B'][1][i]+.012 for i in range(3))
    def vertex_touch(a,b):
        for v in a['V']:
            hit,normal,idx,d=b['Tree'].find_nearest(v)
            if d is not None and d<=.008:return True
        return False
    def center_inside(a,b):
        # Closed solid: majority of three independent parity rays starting
        # at an actual source vertex; BVH surface contact checked earlier.
        p=a['V'][0];votes=0
        for direction in (Vector((1,.127,.211)).normalized(),Vector((.191,1,.037)).normalized(),Vector((.103,.239,1)).normalized()):
            q=p.copy();hits=0
            for _ in range(64):
                pos,n,i,d=b['Tree'].ray_cast(q,direction,100.)
                if pos is None:break
                hits+=1;q=pos+direction*1e-5
            votes+=hits%2
        return votes>=2
    for i,n in enumerate(names):
        a=leaves[n]
        for m in names[i+1:]:
            b=leaves[m]
            if not close(a,b):continue
            why='TriangleIntersection' if a['Tree'].overlap(b['Tree']) else 'Touch' if vertex_touch(a,b) or vertex_touch(b,a) else 'Contained' if center_inside(a,b) or center_inside(b,a) else None
            if why:edges[n].append(m);edges[m].append(n);contacts.append([n,m,why])
    seen={root};todo=[root]
    while todo:
        for n in edges[todo.pop()]:
            if n not in seen:seen.add(n);todo.append(n)
    return {'Connected':len(seen),'Leaves':len(names),'Disconnected':sorted(set(names)-seen),'ContactEdges':contacts}
def raw_file(f):
 raw=f.read_bytes();magic,ver,length=struct.unpack_from('<4sII',raw);ck(magic==b'glTF'and ver==2 and len(raw)==length,'raw glb');n,tag=struct.unpack_from('<I4s',raw,12);ck(tag==b'JSON','raw json')
 j=json.loads(raw[20:20+n]);ck(not j.get('images') and not j.get('skins') and not j.get('animations') and all('uri'not in b for b in j['buffers']),'embedded static solid-color art only')
 counts=[]
 for m in j['meshes']:
    c=0
    for p in m['primitives']:
      ck(p.get('mode',4)==4 and 'POSITION'in p['attributes'] and 'NORMAL'in p['attributes'] and 'TEXCOORD_0'in p['attributes'],'actual triangles/normals/UV')
      n=j['accessors'][p['indices']]['count']if 'indices'in p else j['accessors'][p['attributes']['POSITION']]['count'];ck(n%3==0,'triangles');c+=n//3
    ck(0<c<20000,'under 20k individual mesh');counts.append(c)
 return sum(counts),max(counts),j
def import_actual(f):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(f));bpy.context.view_layer.update()
 root=bpy.data.objects.get('PieceRoot');ck(root is not None and root.type=='EMPTY','actual source root')
 ck(set(bpy.context.scene.objects)==set([root]+list(root.children_recursive)),'nothing extra outside piece')
 leaves={}
 for o in root.children_recursive:
    ck(o.type=='MESH','only actual passive mesh leaves');m=o.data;m.calc_loop_triangles();v=[o.matrix_world@x.co for x in m.vertices];fs=[tuple(t.vertices)for t in m.loop_triangles]
    ck(bool(fs)and m.uv_layers is not None and all(math.isfinite(q)for p in v for q in p),'true finite geometry')
    leaves[o.name]={'V':v,'F':fs,'B':[[min(p[i]for p in v)for i in range(3)],[max(p[i]for p in v)for i in range(3)]],'Tree':BVHTree.FromPolygons(v,fs,all_triangles=True)}
 return leaves
def bounds(leaves):
 vs=[(v.x,v.z,-v.y)for z in leaves.values()for v in z['V']]
 return [[min(v[i]for v in vs)for i in range(3)],[max(v[i]for v in vs)for i in range(3)]]
def distseg(p,a,b):
 x,z=p;dx=b[0]-a[0];dz=b[1]-a[1];n=dx*dx+dz*dz;t=max(0,min(1,((x-a[0])*dx+(z-a[1])*dz)/n))if n else 0
 return math.hypot(x-a[0]-dx*t,z-a[1]-dz*t)
def obs(p,o):
 if o['Type']=='Rect':
    b=o['Box'];return math.hypot(max(b[0]-p[0],0,p[0]-b[2]),max(b[1]-p[1],0,p[1]-b[3]))
 if o['Type']=='Circle':return math.hypot(p[0]-o['Center'][0],p[1]-o['Center'][1])-o['Radius']
 return distseg(p,o['A'],o['B'])-o['Radius']
def actual_points(g,row):
 x,y,z=row['PlacementPlotLocalXYZ'];t=math.radians(row['YawDegrees']);ct,st=math.cos(t),math.sin(t)
 return [(x+q.x*ct-q.y*st,y+q.z,z-q.x*st-q.y*ct) for q in g]
raw={};geo={}
for key,row in data['RawMeshes'].items():
 f=P/row['RelativeFile'];ck(sha(f)==row['SHA256'],'exact raw hash')
 tri,mx,j=raw_file(f);g=import_actual(f);b=bounds(g)
 ck(tri==row['Triangles']==sum(len(x['F'])for x in g.values()) and mx==row['MaxMeshTriangles'],'raw/fresh mesh triang parity')
 ck(all(abs(a-c)<2e-5 for aa,cc in zip(b,row['BoundsRobloxXYZ']) for a,c in zip(aa,cc)),('actual exact bounds',key,b))
 conn=connected(g,next(iter(g)));ck(not conn['Disconnected'],('actual isolated visible leaf',key,conn['Disconnected']))
 emitting=[m.get('name')for m in j.get('materials',[])if any(x>0 for x in m.get('emissiveFactor',[]))]
 if 'InteriorLight_' in key:ck(bool(emitting),'actual light diffuser emissive raw; no real Light object')
 raw[key]={'SHA256':sha(f),'Bounds':b,'Triangles':tri,'MaxMeshTriangles':mx,'Connected':conn['Connected'],'Leaves':len(g),'EmissiveMaterials':emitting}
 geo[key]=g
for k,r in raw.items():
 if k.endswith('_LOD1'):
    n=raw[k[:-5]];ck(r['Triangles']<=n['Triangles'],'near/far nonincreasing geometry')
    ck(all(abs(a-b)<2e-5 for v,w in zip(r['Bounds'],n['Bounds'])for a,b in zip(v,w)),('near/far exact envelope',k,r['Bounds'],n['Bounds']))
ids={r['PieceId']for r in data['Pieces']};expected={k for k,r in kit['PieceRows'].items()if r['Category']=='IndividualCeilingLight' or k.startswith('Service:')or r['Category']=='IndividualGalleryPlaque'}
ck(ids==expected and len(ids)==len(data['Pieces'])==47,'exact 47 and only approved plan IDs')
segments=[(a,b)for v in plan['Routes'].values()for a,b in zip(v,v[1:])]
fit=[]
for row in data['Pieces']:
 pid=row['PieceId'];cat=row['Category'];ck(row['RequiresAll']==kit['PieceRows'][pid]['RequiresAll'],'no changed purchase prereq')
 for lod in(False,True):
    key=row['LOD1AssetKey']if lod else row['NearAssetKey'];leaves=geo[key]
    points=actual_points([v for g in leaves.values()for v in g['V']],row);x,y,z=row['PlacementPlotLocalXYZ'];bx=[[min(p[i]for p in points)for i in range(3)],[max(p[i]for p in points)for i in range(3)]]
    f={'PieceId':pid,'Tier':'LOD1'if lod else'Near','ActualWorldPlotBoundsXYZ':bx}
    if cat=='IndividualCeilingLight':
      ck(abs(y-(h(x,z)-.10))<1e-7,'actual exact roof midpoint')
      clearance=100.;roof_contact=0.;sample=0
      for name,g in leaves.items():
        for a,b,c in g['F']:
          aa,bb,cc=g['V'][a],g['V'][b],g['V'][c]
          for i in range(4):
            for j in range(4-i):
             u,v=i/3,j/3;p=aa+(bb-aa)*u+(cc-aa)*v;q=actual_points([p],row)[0];gap=h(q[0],q[2])-q[1];sample+=1
             if name=='MountContactTaper':
                roof_contact=max(roof_contact,-gap);ck(gap>=-.016,('intended small ceiling contact only',pid,name,gap))
             else:
                clearance=min(clearance,gap);ck(gap>=.001,('noncontact fixture clear under roof',pid,name,gap))
      ck(bx[0][1]>=row['OriginalPlanPlacement']['FixtureMinY'],'above real planned minimum')
      f.update({'RoofAnalyticSamples':sample,'SmallIntentionalContactMax':roof_contact,'NonContactMinimumRoofGap':clearance})
    elif cat=='IndividualGalleryPlaque':
      radius=max(math.hypot(q[0]-x,q[2]-z)for q in points);rd=min(distseg((x,z),a,b)for a,b in segments);od=min(obs((x,z),o)for o in plan['ConservativeHorizontalObstacles'])
      ck(abs(bx[0][1]-.04)<2e-5,'actual base on bought foundation')
      ck(rd-radius>1.273+.20,('actual route padded residual',pid,rd,radius));ck(od-radius>.08,('no actual obstacle overlap',pid,od,radius))
      rect=kit['PieceRows'][row['RequiresAll'][0]]['PlacementPlan']['RectXZ']
      ck(rect[0]<=bx[0][0] and bx[1][0]<=rect[2] and rect[1]<=bx[0][2] and bx[1][2]<=rect[3],'only exact prerequisite bay support')
      f.update({'ActualConservativeRadius':radius,'MinRouteCenterDistance':rd,'MinObstacleDistance':od,'AvatarPaddedResidual':rd-radius-1.273})
    elif pid.startswith('Service:') and 'OwnerBadge' not in pid:
      r=[-7.125,-32.075,-4.875,-30.925]if pid.startswith('Service:Build')else[7.775,-30.01,13.025,-28.19]
      ck(r[0]-2e-5<=bx[0][0] and bx[1][0]<=r[2]+2e-5 and r[1]-2e-5<=bx[0][2] and bx[1][2]<=r[3]+2e-5,('exact service footprint envelope',pid,bx))
    elif 'OwnerBadge' in pid:ck(bx[0][1]>8,'owner frame/blank plate above entry actual aperture')
    fit.append(f)
# Each dependent paid service item must physically attach to prior paid
# piece at exact source plan position, no floating standalone item.
by={x['PieceId']:x for x in data['Pieces']};pair=[]
for k,dep in [('BuildDisplay','BuildCounterBase'),('BuildPlaque','BuildCounterBase'),('ReceptionCounterTop','ReceptionBase'),('RegisterDevice','ReceptionCounterTop'),('RegisterLight','RegisterDevice'),('OwnerBadgePlate','OwnerBadgeFrame')]:
 for lod in(False,True):
    a,b=by['Service:'+k],by['Service:'+dep];ga,gb=geo[a['LOD1AssetKey']if lod else a['NearAssetKey']],geo[b['LOD1AssetKey']if lod else b['NearAssetKey']]
    def comb(g,r):
        vs=[];fs=[]
        for leaf in g.values():
            st=len(vs);vs.extend(Vector(p)for p in actual_points(leaf['V'],r));fs.extend(tuple(st+x for x in f)for f in leaf['F'])
        return vs,fs,BVHTree.FromPolygons(vs,fs,all_triangles=True)
    va,fa,ta=comb(ga,a);vb,fb,tb=comb(gb,b)
    d=min([tb.find_nearest(v)[3]for v in va if tb.find_nearest(v)[3]is not None]+[ta.find_nearest(v)[3]for v in vb if ta.find_nearest(v)[3]is not None])
    ck(bool(ta.overlap(tb))or d<.012,('dependent service actual physical attachment',k,dep,d))
    pair.append({'Part':k,'PaidParent':dep,'Tier':'LOD1'if lod else'Near','MinimumActualVertexSurfaceDistance':d,'ActualTriangleIntersection':bool(ta.overlap(tb))})
result={'Schema':'TempestTideUnifiedInteriorActualFixtureProofV1','SourceOnly':True,'NativeStudioVerified':False,'BindingSHA256':sha(B),'ExactKitSHA256':sha(K),'ExactPlanSHA256':sha(L),'Checks':count,'RawActualFreshMeshes':raw,'ExactFit':fit,'DependencyPhysicalAttachment':pair,'NoNativeActivation':True}
(P/'reports'/'UNIFIED_INTERIOR_FIXTURES_ACTUAL_PROOF.json').write_text(json.dumps(result,indent=2)+'\n')
print('INTERIOR FIXTURE ACTUAL',count,'checks',len(raw),'raw',len(fit),'exact placement tiers',flush=True)
