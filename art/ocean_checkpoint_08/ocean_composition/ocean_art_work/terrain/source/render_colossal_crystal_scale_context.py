"""True installed colossal crystal and actual validated KRAKEN visual scale
context. Source CameraMath normal flight orbit, actual actor/route proof,
actual raw approved vessel pose neutral frame 1; scale 1 no fake gameplay.
"""
import bpy,math,json,hashlib,collections,sys
from pathlib import Path
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent;args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else [];assert '--assemble-only'in args
ns={'__file__':str(P/'assemble_majestic_scene_and_rank.py')};exec((P/'assemble_majestic_scene_and_rank.py').read_text(),ns);S=ns['S'];B=ns['B'];sha=ns['sha'];C=ns['C'];A=ns['A'];Q=json.load(open(P/'colossal_scale_camera_source_candidates.json'));assert Q['ExactRankedSourcePlacementSHA256']==A['WholeArtPlacementSHA256']
root=WORK/'submarine_fleet_stylized'/'delivery'/'KRAKEN_04';raw=root/'KRAKEN_04.glb';sourceProof=json.load(open(root/'KRAKEN_04_reimport.json'));rig=json.load(open(root/'KRAKEN_04_rig.json'));assert sourceProof['status']=='PASS'and rig['frameId']=='KRAKEN-04'and rig['scale']==1 and sha(raw)=='6983404a9d0f19e0e7cee396d4e531f260e55d0abf4ee353a44e9b4763e68aa9'
before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(raw));imported=[o for o in bpy.data.objects if o not in before];S.frame_set(int(sourceProof['actualImportFirstKeyFrame']));bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();parts=[];verts=[];counts=[];authoredBoxCorners=[];meshTriangles=[]
# Independent authoring surface proof intentionally samples each leaf's bounding-box
# corners (not vertex union). Match that same definition, then separately verify
# the actual posed raw vertex bounds lie inside it and the rig's true Idle roots.
sourceRoot=next(o for o in imported if o.name=='SubRoot');basisRuntime=Matrix(((0,-1,0),(0,0,1),(-1,0,0)));basisInverse=basisRuntime.transposed();idleErrors=[]
assert len(imported)==len(rig['rigNodes'])
for o in imported:
 row=rig['rigNodes'][o.name];assert row['parent']==(o.parent.name if o.parent else None) and row['kind']==o.type
 m=sourceRoot.matrix_world.inverted()@o.matrix_world;rr=basisRuntime@m.to_quaternion().to_matrix()@basisInverse;tt=basisRuntime@m.translation;actual=[*tt,*rr[0],*rr[1],*rr[2]];expect=row['poses']['Idle']['rootCFrame'];idleErrors.append(max(abs(a-b)for a,b in zip(actual,expect)))
assert max(idleErrors)<.003, max(idleErrors)
for o in imported:
 if o.type!='MESH':continue
 e=o.evaluated_get(dg);me=bpy.data.meshes.new_from_object(e,preserve_all_data_layers=True,depsgraph=dg) if any(m.type=='ARMATURE'for m in o.modifiers) else o.data.copy();local=e.matrix_world.copy();me.calc_loop_triangles();count=len(me.loop_triangles);assert count<20000;counts.append(count);parts.append((me,local,o.name));offset=len(verts);verts.extend(local@v.co for v in me.vertices);meshTriangles.extend(tuple(offset+i for i in t.vertices)for t in me.loop_triangles);authoredBoxCorners.extend(o.matrix_world@Vector(c)for c in o.bound_box)
assert len(parts)==sourceProof['meshLeaves']and sum(counts)==sourceProof['actualTriangles'],(len(parts),sum(counts),sourceProof['meshLeaves'],sourceProof['actualTriangles'])
lo=Vector([min(v[i]for v in verts)for i in range(3)]);hi=Vector([max(v[i]for v in verts)for i in range(3)]);bounds=json.load(open(root/'KRAKEN_04_surface_proof.json'))['Game']['gameArtWorldBoundsSource'];boxlo=Vector([min(v[i]for v in authoredBoxCorners)for i in range(3)]);boxhi=Vector([max(v[i]for v in authoredBoxCorners)for i in range(3)]);assert max(abs(a-b)for a,b in zip(list(boxlo)+list(boxhi),bounds[0]+bounds[1]))<.025,(boxlo,boxhi,bounds);assert all(boxlo[i]-.001<=lo[i]<=hi[i]<=boxhi[i]+.001 for i in range(3));print('ACTUAL REIMPORTED IDLE RIG',max(idleErrors),'LEAF BOX',boxlo,boxhi,'RAW VERTEX UNION',lo,hi,flush=True)
carrierBVH=BVHTree.FromPolygons(verts,meshTriangles,all_triangles=True)
for o in imported:bpy.data.objects.remove(o,do_unlink=True)
DG=bpy.context.evaluated_depsgraph_get();hero=[o for o in C.objects if o.name.startswith('MajesticCrystal_Crown__')];assert hero;samples=[]
for o in hero:
 f=list(o.data.polygons);samples.extend(o.matrix_world@p.center for p in f[::max(1,len(f)//96)])
samples=samples[:100];corners=[Vector((x,y,z))for x in (lo.x,hi.x)for y in (lo.y,hi.y)for z in (lo.z,hi.z)];hf=math.tan(math.radians(67/2))*16/9;vf=math.tan(math.radians(67/2))
def basis(q):
 a=B(q['Camera']);t=B(q['Focus']);f=(t-a).normalized();r=f.cross(Vector((0,0,1))).normalized();u=r.cross(f);return a,f,r,u

def proj(v,b):
 a,f,r,u=b;d=v-a;z=f.dot(d)
 return None if z<=.05 else(.5+.5*r.dot(d)/(z*hf),.5+.5*u.dot(d)/(z*vf),z)

def box(ps):return [min(p[0]for p in ps),min(p[1]for p in ps),max(p[0]for p in ps),max(p[1]for p in ps)]
def area(a):return max(0,a[2]-a[0])*max(0,a[3]-a[1])
def overlap(a,b):return max(0,min(a[2],b[2])-max(a[0],b[0]))*max(0,min(a[3],b[3])-max(a[1],b[1]))
def tr(q):
 f=q['ActualHorizontalLook'];yaw=math.atan2(-f[2],f[0]);return Matrix.Translation(B(q['Actor']))@Matrix.Rotation(yaw,4,'Z')
def raypoints(q,excludeCarrier=False,projected=False):
 b=basis(q);a=b[0];visible=[];inv=tr(q).inverted();localCam=inv@a
 for p in samples:
  s=proj(p,b)
  if not s or not(0<=s[0]<=1 and 0<=s[1]<=1):continue
  d=p-a;l=d.length;hit,pt,n,face,o,m=S.ray_cast(DG,a,d/l,distance=l+.016)
  if hit and o.name.startswith('MajesticCrystal_Crown__'):
   if excludeCarrier:
    localPoint=inv@p;localDelta=localPoint-localCam;carrierHit=carrierBVH.ray_cast(localCam,localDelta.normalized(),localDelta.length-.015)
    if carrierHit[0] is not None:continue
   visible.append(s)
 return visible
rank=[]
for q in Q['ActualConservativeVisualArtClearanceCandidates']:
 b=basis(q);a=b[0];actor=B(q['Actor']);d=actor-a;l=d.length;hit,pt,n,face,o,m=S.ray_cast(DG,a,d/l,distance=l-.20)
 if hit:continue
 mat=tr(q);ps=[proj(mat@v,b)for v in corners]
 if any(x is None for x in ps):continue
 ship=box(ps);sw=ship[2]-ship[0];sh=ship[3]-ship[1]
 if min(ship[0],ship[1],1-ship[2],1-ship[3])<.045 or not .12<=sw<=.52 or sh>.68:continue
 vv=raypoints(q)
 if len(vv)<13:continue
 cb=box(vv);cw=cb[2]-cb[0];ch=cb[3]-cb[1];ov=overlap(ship,cb)/max(.0001,area(cb));
 if ch<.28 or ov>.66:continue
 survivors=raypoints(q,excludeCarrier=True);actualN=len(survivors)
 if actualN<max(12,int(len(vv)*.58)):continue
 sb=box(survivors);actualVH=sb[3]-sb[1]
 if actualVH<.28:continue
 score=actualVH*12+area(sb)*25+actualN*.09-ov*10-abs(sw-.32)*6 + (ship[1]>.08)*.2
 rank.append((score,q,ship,cb,len(vv),ov))
assert rank,'No legitimate whole carrier and real crystal framing, do not fake scale';rank.sort(key=lambda v:v[0],reverse=True);print('ACTUAL SCALE legitimate candidates',len(rank),flush=True)
# Place actual physical source-scale model once, permit fallback candidates
# only if raw geometry visible; preserve actual neutral source model pivot.
SC=bpy.data.collections.new('ScaleExhibitActualKRAKENOnly');S.collection.children.link(SC);selected=None;placed=[]
for score,q,ship,cb,n,ov in rank[:12]:
 for o in placed:bpy.data.objects.remove(o,do_unlink=True)
 placed=[];mat=tr(q)
 for me,local,name in parts:
  o=bpy.data.objects.new('ActualKRAKENScaleExhibit__'+name,me);SC.objects.link(o);o.matrix_world=mat@local;o['TT_SourceArtOnlyScaleContext']=True;placed.append(o)
 bpy.context.view_layer.update();DG=bpy.context.evaluated_depsgraph_get();visible=raypoints(q)
 if len(visible)>=max(12,int(n*.58)):
  print('EXACT INSTANCED VISIBILITY',q['CandidateId'],len(visible),'from',n,flush=True)
  selected=(score,q,ship,cb,n,ov,len(visible));break
assert selected,'Actual scale exhibit obscures too much real crystal; no fabricated scale preview';score,q,ship,cb,n,ov,vis=selected;print('ACTUAL CHOSEN SCALE',q['CandidateId'],q['Actor'],q['Camera'],q['Focus'],ship,cb,'real crystal',vis,'vs',n,flush=True)
# Reuse existing actual source world optics/palette helper; no new effects
# beyond offline illumination and original source scene. Camera truly normal
# Flight CameraMath goal but no live actor state/capture.
V=json.load(open(P/'majestic_review_views_final_candidate.json'));E=json.load(open(P/'majestic_actual_ambient_final_snapshots.json'));Opt=json.load(open(P/'MajesticActualReviewOpticalRayPaths.json'));old=(P/'render_final_rich_views.py').read_text();st=old.index('# Actual native-designed textured Beam analogue.');en=old.index('# Save one corrected portable actual source rich scene');env={'__file__':str(P/'render_final_rich_views.py'),'bpy':bpy,'math':math,'json':json,'hashlib':hashlib,'sys':sys,'Path':Path,'Vector':Vector,'Matrix':Matrix,'P':P,'OUT':OUT,'WORK':WORK,'S':S,'V':V,'E':E,'Opt':Opt,'blocked':{'ShelfBackgroundSchoolB'},'args':args,'B':B,'fromB':lambda p:[p.x,p.z,-p.y]};exec(old[st:en],env);env['styles']['DeepGrotto']=(.12,.83,(.53,.76,1),.26,(.002,.012,.050,1),(.008,.079,.16,1),(.006,.044,.13,1),.42,155,11500,(.69,.85,1),9000)
camd=bpy.data.cameras.new('ActualFlight67ScaleExhibit');cam=bpy.data.objects.new('ActualFlight67ScaleExhibit',camd);S.collection.objects.link(cam);cam.location=B(q['Camera']);cam.rotation_euler=(B(q['Focus'])-cam.location).to_track_quat('-Z','Y').to_euler();camd.lens=18/hf;camd.clip_start=.1;camd.clip_end=1300;S.camera=cam
view={'Name':'ColossalCrystalActualScaleContext','Zone':'DeepGrotto','Camera':q['Camera'],'Actor':q['Actor'],'Target':q['Target'],'Frame':'KRAKEN','Lens':camd.lens};env['apply'](view)
S.cycles.samples=38;S.cycles.adaptive_threshold=.035;S.render.resolution_x=1152;S.render.resolution_y=648;S.render.resolution_percentage=100;S.render.filepath=str(OUT/'preview'/'Ocean_ColossalCrystal_Actual_KRAKEN_ScaleContext.png');bpy.ops.render.render(write_still=True);fp=Path(S.render.filepath);proof={'WorldPlacementPlanSHA256':A['WholeArtPlacementSHA256'],'CrystalInstalledHeightStuds':47.28000068664551,'CrystalActualSourceModelKey':'Habitat_ColossalCrystalCrown_A','KRAKENActualRawGLBSHA256':sha(raw),'KRAKENActualNeutralRawVertexBounds':[list(lo),list(hi)],'KRAKENActualNeutralLeafBoundingBoxUnion':[list(boxlo),list(boxhi)],'KRAKENExactAuthoringLeafBoxProofBounds':bounds,'MaxActualReimportIdleRootError':max(idleErrors),'KRAKENActualUnscaledLengthStuds':hi.x-lo.x,'KRAKENRenderedScale':1.0,'KRAKENActualMeshLeaves':len(parts),'KRAKENActualTriangles':sum(counts),'ExactActualNormalFlightSourceCamera':q,'ActualCarrierWholeScreenBox':ship,'ActualCrystalScreenBoxBeforeCarrier':cb,'ActualVisibleCrystalSourceSurfaceRaysBeforeCarrier':n,'ActualVisibleCrystalSourceSurfaceRaysWithCarrier':vis,'ActualImagePath':str(fp),'ActualImageSHA256':sha(fp),'ImageDimensions':[1152,648],'NativeVerified':False,'ActualSourceArtScaleExhibitOnly':True,'NoPlayerStateOrCaptureClaimed':True};(OUT/'exports'/'ColossalCrystal_Actual_KRAKEN_ScaleProof.json').write_text(json.dumps(proof,indent=2));print('SCALE ACTUAL RENDER',fp,proof['ActualImageSHA256'],flush=True)
