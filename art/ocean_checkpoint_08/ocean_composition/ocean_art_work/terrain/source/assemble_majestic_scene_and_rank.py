"""Assemble exact frozen larger ocean art into actual Blender world IN
MEMORY, retain original source files, no native authority. Rank genuine
source-admitted actor approach views by real rendered geometry surface rays.
The same deterministic assembly is reused by the final preview renderer."""
import bpy,math,json,hashlib,collections,sys
from pathlib import Path
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent;S=bpy.context.scene
M=json.load(open(P/'majestic_layout_proposal.json'));N=json.load(open(P/'natural_clusters_final.json'));SC=json.load(open(P/'scenic_composition_final.json'));src=json.load(open(OUT/'exports'/'MajesticWholeSourceValidation.json'));assert src['NewMajesticPlacements']==len(M['NewMajesticPlacements'])and src['IndependentlyValidatedExactOrientedPlacements']==len(M['NewOrientedPlacements'])
def sha(x):return hashlib.sha256(x.read_bytes()).hexdigest()
assert sha(P/'natural_clusters_final.json')==M['PriorNaturalSHA256'] and sha(P/'scenic_composition_final.json')==M['PriorScenicSHA256']
def B(p):return Vector((p[0],-p[2],p[1]))
# Source original scene base exact existing old optional models; all original
# canonical geometry, visuals and dynamic art sources actually already loaded.
oldIDs={q['Id']for q in N['Placements']+SC['Placements']};assert len(oldIDs)==97
for q in oldIDs:assert any(o.name.startswith(q+'__')for o in bpy.data.objects),q
removed=[]
for q in M['ReplacedPriorOptionalArt']:
 obs=[o for o in list(bpy.data.objects)if o.name.startswith(q['Id']+'__')];assert obs and q['Id']in oldIDs;removed.append({'Id':q['Id'],'ActualMeshes':len(obs)})
 for o in obs:bpy.data.objects.remove(o,do_unlink=True)
for o in list(bpy.data.objects):
 if o.get('PlacementKind')=='ActualCurrentCarrierScalePreview':o.hide_render=True;o.hide_viewport=True
 elif o.get('PlacementKind') in ('ActualExistingSourceAmbientSchool_RenderOnly','ActualOptionalSourceSchoolPreviewOnly')or o.get('RenderOnlyOriginalNativeOpticalDesign'):bpy.data.objects.remove(o,do_unlink=True)
# Exact actual bed visual ray support check for physically harmless mats.
# Use original real terrain bed meshes only, not collisions or imagined floor.
BP=OUT/'benthic';BM=json.load(open(BP/'reports'/'BenthicFloorAssetManifest.json'));BV=json.load(open(BP/'reports'/'BenthicCanonicalFloorValidation.json'));assert BV['VisualOnly']and BV['NoCollider']and BV['MaximumActualVisualOffsetAboveFloor']<=.10
bf=[o for o in bpy.context.scene.objects if o.type=='MESH' and (o.get('Kind')=='CanonicalBedVisualOnly'or o.name.startswith('TT_Bed_')) and not o.hide_render];assert bf, 'actual bed meshes missing'
verts=[];faces=[]
for o in bf:
 m=o.data;m.calc_loop_triangles();off=len(verts);verts.extend(tuple(o.matrix_world@v.co)for v in m.vertices);faces.extend(tuple(off+i for i in q.vertices)for q in m.loop_triangles)
bvh=BVHTree.FromPolygons(verts,faces,all_triangles=True);del verts,faces
Bsample=json.load(open(BP/'reports'/'BenthicActualFloorSamples.json'));bProof=[]
for row in Bsample:
 if row['Key'].endswith('_LOD1'):continue
 q=row['SamplesRobloxXYZ'];stride=max(1,len(q)//10000);seen=0;above=0;below=0;miss=0;lo=99;hi=-99
 for a in q[::stride]:
  p=B(a);hit,n,i,d=bvh.ray_cast(p+Vector((0,0,1)),Vector((0,0,-1)),2)
  if hit is None:miss+=1;continue
  h=p.z-hit.z;lo=min(lo,h);hi=max(hi,h);seen+=1;above+=int(h>.0015);below+=int(h<-.0015)
 bProof.append({'Key':row['Key'],'SampledActualNearFloorSurface':seen,'VisibleAboveActualBed':above,'UnderSmallActualVisualRelief':below,'MissingTrueBedRay':miss,'VisibleFraction':above/max(1,seen),'MinActualOffsetFromVisualBed':lo,'MaxActualOffsetFromVisualBed':hi})
 print('ACTUAL VISUAL BED MAT',bProof[-1],flush=True)
# Add exact real current near art geometry. Model source meshes/palettes
# copied unchanged, no hidden helper or manual fish. Ground pivot transforms.
C=bpy.data.collections.get('16_MajesticOceanActualProposedArt')or bpy.data.collections.new('16_MajesticOceanActualProposedArt');S.collection.children.link(C);cache={};assembly=[];new=M['NewMajesticPlacements']+M['NewOrientedPlacements']
for p in new:
 k=p['Template'];m=M['Assets'][k];path=WORK/m['Path'];assert sha(path)==m['SHA256'];lp=WORK/m.get('LOD1Path',m['Path'].replace('.glb','_LOD1.glb'));assert sha(lp)==m['LOD1SHA256']
 if k not in cache:
  before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path));objs=[o for o in bpy.data.objects if o not in before];bpy.context.view_layer.update();rows=[(o.data.copy(),o.matrix_world.copy(),o.name)for o in objs if o.type=='MESH'];assert rows
  for o in objs:bpy.data.objects.remove(o,do_unlink=True)
  cache[k]=rows
 tr=Matrix.Translation(B(p['Position']))@Matrix.Rotation(math.radians(p['YawDeg']),4,'Z')@Matrix.Scale(p['Scale'],4);vv=[];counts=[]
 for me,local,name in cache[k]:
  o=bpy.data.objects.new(p['Id']+'__'+name,me);C.objects.link(o);o.matrix_world=tr@local;o['ActualSourceTemplate']=k;o['PlacementKind']='MajesticActualProposedArt';o['TT_NoLiveAuthority']=True;vv.extend(o.matrix_world@v.co for v in me.vertices);me.calc_loop_triangles();counts.append(len(me.loop_triangles))
 x,y,z=p['Position'];rr=max(math.hypot(a.x-x,-a.y-z)for a in vv);hh=max(a.z-y for a in vv);assert rr<=p['Radius']+.003 and hh<=p['Height']+.003 and max(counts)<20000,(p['Id'],rr,hh)
 assembly.append({'Id':p['Id'],'Template':k,'WorldPosition':p['Position'],'Scale':p['Scale'],'YawDeg':p['YawDeg'],'ActualNearRadius':rr,'ActualNearTop':hh,'NearMeshCount':len(counts),'ActualNearTriangles':sum(counts),'MaxIndividualTriangles':max(counts),'SourceSHA256':m['SHA256'],'LOD1SHA256':m['LOD1SHA256']})
# Actual floor art near source files authored with exact world node pivots.
BC=bpy.data.collections.new('17_ActualBenthicFloorVisualOnly');S.collection.children.link(BC)
for q in BM['Assets']:
 if q['LOD']:continue
 path=BP/q['Path'];assert sha(path)==q['SHA256'];before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path));obs=[o for o in bpy.data.objects if o not in before];me=[o for o in obs if o.type=='MESH'];assert len(me)==q['Meshes'];bpy.context.view_layer.update()
 for o in me:
  mat=o.matrix_world.copy();o.parent=None;o.matrix_world=mat
  for c in list(o.users_collection):c.objects.unlink(o)
  BC.objects.link(o);o['PlacementKind']='BenthicFloorActualVisualOnly';o['SourceFloorProofSHA256']=sha(BP/'reports'/'BenthicCanonicalFloorValidation.json')
 for o in obs:
  if o.type!='MESH':bpy.data.objects.remove(o,do_unlink=True)
bpy.context.view_layer.update();A={'WholeArtPlacementSHA256':sha(P/'majestic_layout_proposal.json'),'CanonicalSourceProofSHA256':sha(OUT/'exports'/'MajesticWholeSourceValidation.json'),'ActualNewNearGeometry':assembly,'OldOptionalOnlyReplaced':removed,'RetainedPriorOptionalArtCount':len(M['RetainedPriorOptionalArtIds']),'NativeVerified':False,'BenthicActualBedRaySupport':bProof,'BenthicSourceProofSHA256':sha(BP/'reports'/'BenthicCanonicalFloorValidation.json'),'BenthicRawSourceManifestSHA256':sha(BP/'reports'/'BenthicFloorAssetManifest.json')}
(OUT/'exports'/'MajesticActualSceneAssemblyProof.json').write_text(json.dumps(A,indent=2));print('ACTUAL MAJESTIC ASSEMBLY',len(assembly),len(removed),'near floor mesh objects',len(BC.objects),flush=True)
# If called by final actual renderer, assembly only, no ranking or save.
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
if '--assemble-only' not in args:
 # Genuine source-admitted full actor local route candidates. Actual real
 # geometry sample/rays rank multi-layer view compositions, not fake props.
 K=json.load(open(P/'majestic_review_camera_source_admitted.json'));assert K['PlacementSHA256']==A['WholeArtPlacementSHA256'];DG=bpy.context.evaluated_depsgraph_get();SAMP={}
 for p in new:
  obs=[o for o in C.objects if o.name.startswith(p['Id']+'__')];arr=[]
  for o in obs:
   # Approx equal world surface coverage using deterministic face sampling.
   faces=list(o.data.polygons);stride=max(1,len(faces)//33)
   for f in faces[::stride]:arr.append(o.matrix_world@f.center)
  # Compact per object family to 80 actual face samples; world positions exact.
  SAMP[p['Id']]=arr[::max(1,len(arr)//52)][:54]
 def basis(q):
  cam=B(q['Camera']);forward=(B(q['Target'])-cam).normalized();right=forward.cross(Vector((0,0,1))).normalized();up=right.cross(forward).normalized();hw=18/q['Lens'];hh=hw*9/16;return cam,forward,right,up,hw,hh
 def project(v,b):
  cam,f,r,u,hw,hh=b;d=v-cam;l=d.dot(f)
  if l<=.05:return None
  return d.dot(r)/(l*hw),d.dot(u)/(l*hh),l
 def actual(q):
  b=basis(q);cam,forward,right,up,hw,hh=b;vis=[]
  for idx,k in enumerate(q['FocusActualIds']):
   arr=SAMP.get(k,[]);px=[];inside=0
   for v in arr:
    p=project(v,b)
    if p is None or abs(p[0])>1 or abs(p[1])>1:continue
    inside+=1;delta=v-cam;l=delta.length;hit,pt,n,face,o,mat=S.ray_cast(DG,cam,delta/l,distance=l+.015)
    if hit and o.name.startswith(k+'__'):px.append(p)
   if px:
    l=min(a[0]for a in px);r=max(a[0]for a in px);t=max(a[1]for a in px);bb=min(a[1]for a in px);w=(r-l)*.5;h=(t-bb)*.5;vis.append({'Id':k,'Index':idx,'Samples':len(arr),'InFrame':inside,'Visible':len(px),'ScreenBox':[(l+1)/2,(bb+1)/2,(r+1)/2,(t+1)/2],'Area':w*h,'Width':w,'Height':h,'CenterX':(r+l)*.25+.5,'CenterY':(t+bb)*.25+.5})
  primary=next((v for v in vis if v['Index']==0),None)
  if not primary or primary['Visible']<6 or primary['Height']<.11:return None
  # Strong source-visible hero occupies meaningful central screen real area,
  # with breathing room + foreground vegetation and visible surroundings.
  area=primary['Area'];h=primary['Height'];ctr=primary['CenterX'];clip=primary['ScreenBox'];score=primary['Visible']/max(1,primary['Samples'])*7+min(.45,area)*38+min(.67,h)*7-abs(ctr-.5)*12
  if min(clip[0],clip[1],1-clip[2],1-clip[3])<.015:score-=3.5
  for r0 in vis:
   if r0['Index']>0 and r0['Visible']>=4:score+=min(.20,r0['Area'])*20+min(1.7,r0['Visible']/10)
  lower=collections.Counter();upper=collections.Counter();bgobjs=collections.Counter()
  for yy in (-.86,-.62,-.38,-.10,.18,.43,.68,.88):
   for xx in (-.86,-.57,-.28,0,.28,.57,.86):
    ray=(forward+right*xx*hw+up*yy*hh).normalized();hit,pt,n,face,o,mat=S.ray_cast(DG,cam,ray,distance=280);c=lower if yy<0 else upper
    if not hit:c['OpenWater']+=1;continue
    nm=o.name
    if o.get('PlacementKind')=='BenthicFloorActualVisualOnly':c['ColoredGround']+=1
    elif nm.startswith('TT_Bed_')or o.get('Kind')=='CanonicalBedVisualOnly':c['PlainBed']+=1
    elif o.get('PlacementKind')=='MajesticActualProposedArt':c['MajesticArt']+=1
    else:c['OtherActualArt']+=1
    if yy>0:bgobjs[nm]+=1
  score+=(lower['ColoredGround']*1.1+lower['MajesticArt']*.6+lower['OtherActualArt']*.27)-lower['PlainBed']*.15
  score+=min(len(bgobjs),7)*.34+upper['MajesticArt']*.35
  score-=max(0,upper['OpenWater']-20)*.20;score-=max(0,max(bgobjs.values(),default=0)-12)*.22
  return {'Score':score,'Primary':primary,'ActualVisibleFocus':vis,'LowerRealRayKinds':dict(lower),'UpperRealRayKinds':dict(upper),'ActualBackgroundObjects':len(bgobjs)}
 ranked=collections.defaultdict(list)
 # Source candidate list includes six nearly identical lens/offset variants
 # per actor. Keep a diverse deterministic source-admitted spread by actual
 # actor area and depth; actual ray scoring still evaluates each retained
 # geometry-supported view, no guess at visibility.
 diverse=collections.defaultdict(list);seen=collections.defaultdict(set)
 for q in K['Admitted']:
  name=q['Name'];key=(round(q['Actor'][0]/3),round(q['Actor'][2]/3),round(q['Actor'][1]/4))
  if key in seen[name]or len(diverse[name])>=34:continue
  seen[name].add(key);diverse[name].append(q)
 candidate_rows=[q for rows in diverse.values()for q in rows];print('Diverse actual admitted actor candidates',len(candidate_rows),{k:len(v)for k,v in diverse.items()},flush=True)
 for i,q in enumerate(candidate_rows):
  r=actual(q)
  if r:ranked[q['Name']].append({**q,'ActualArtRayProof':r})
  if (i+1)%100==0:print('RANKED actual candidates',i+1,flush=True)
 for name,rows in ranked.items():
  rows.sort(key=lambda q:q['ActualArtRayProof']['Score'],reverse=True);best=rows[0];print(name,len(rows),'best',best['CandidateId'],round(best['ActualArtRayProof']['Score'],2),best['Camera'],best['Actor'],best['ActualArtRayProof']['LowerRealRayKinds'],[(r['Id'],round(r['Area'],3))for r in best['ActualArtRayProof']['ActualVisibleFocus']],flush=True)
 V={'WholeArtPlacementSHA256':A['WholeArtPlacementSHA256'],'ActualSceneAssemblyProofSHA256':sha(OUT/'exports'/'MajesticActualSceneAssemblyProof.json'),'SourceAdmittedCandidateCount':len(K['Admitted']),'DistinctActualRayRankedCandidates':len(candidate_rows),'NativeVerified':False,'Ranked':{k:v[:12]for k,v in ranked.items()}};(OUT/'exports'/'MajesticSceneCameraRanked.json').write_text(json.dumps(V,indent=2));print('MAJESTIC WORLD actual rank families',len(ranked),flush=True)
