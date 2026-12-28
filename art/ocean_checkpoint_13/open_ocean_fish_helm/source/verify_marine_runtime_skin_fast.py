"""Actual imported rest bones, weights and vertices, exact current deployed
fallback angles for the unintegrated species. Vectorized exact linear skin
matrix pose benchmark for all 320 states/phases per LOD, independently
cross-checked against actual Blender evaluated armature geometry in every
state (one full actual real vertex comparison each). Not a native game test.
"""
import bpy,numpy as np,math,sys,hashlib,json,time
from pathlib import Path
from mathutils import Vector,Quaternion
P=Path(__file__).resolve().parent;sys.path.insert(0,str(P));from build_creatures import SPEC;from verify_creatures import evaluated;from verify_native_motion import angle,classify,STATES,RUNTIME
ROOT=P.parent;headhash=hashlib.sha256(RUNTIME.read_bytes()).hexdigest();args=sys.argv[sys.argv.index('--')+1:]if'--'in sys.argv else [];keys=args[0].split(',')if args else list(SPEC)
def mat(m):return np.array(m,dtype=np.float64)
def rotation(axis,a):
 x,y,z=axis;c=math.cos(a);s=math.sin(a);t=1-c
 out=np.eye(4);out[:3,:3]=[[c+x*x*t,x*y*t-z*s,x*z*t+y*s],[y*x*t+z*s,c+y*y*t,y*z*t-x*s],[z*x*t-y*s,z*y*t+x*s,c+z*z*t]]
 return out
def verify(sp,lod):
 s=SPEC[sp];key=s['key'];path=ROOT/'models'/key/(key+(''if lod==0 else '_LOD'+str(lod))+'.glb')
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)];assert len(meshes)==1
 arm.animation_data.action=None
 for track in arm.animation_data.nla_tracks:track.mute=True
 for pb in arm.pose.bones:pb.matrix_basis.identity()
 bpy.context.view_layer.update();o=meshes[0];bons=list(arm.data.bones);names=[b.name for b in bons];idx={n:i for i,n in enumerate(names)};parents=[idx[b.parent.name]if b.parent else -1 for b in bons];assert all(p<i for i,p in enumerate(parents));armworld=mat(arm.matrix_world);mworld=mat(o.matrix_world);mrel=np.linalg.inv(armworld)@mworld
 R=np.array([mat(b.matrix_local)for b in bons]);RI=np.linalg.inv(R);local=np.array([R[i] if p<0 else RI[p]@R[i]for i,p in enumerate(parents)])
 V=np.array([[v.co.x,v.co.y,v.co.z,1.]for v in o.data.vertices]);W=np.zeros((len(V),len(bons)),dtype=np.float64);group={x.index:x.name for x in o.vertex_groups}
 for i,v in enumerate(o.data.vertices):
  for g in v.groups:
   if g.weight>1e-7:W[i,idx[group[g.group]]]=g.weight
 assert np.min(W.sum(axis=1))>.999 and np.max(W.sum(axis=1))<1.001
 W/=W.sum(axis=1,keepdims=True);V_arm=(mrel@V.T).T
 entries=[]
 for i,b in enumerate(bons):
  if (kind:=classify(b.name)):
   axis=b.matrix_local.to_3x3().inverted_safe()@Vector((1,0,0)if kind[0]=='Fin'else(0,0,1));entries.append((i,kind,axis.normalized()))
 neutral=evaluated(meshes);norm=s['L']/(neutral[:,0].max()-neutral[:,0].min());lim=math.hypot(s['L']*.5,s['R']);maxR=maxZ=0.;maxCross=0.;posecount=0;cross=0;worst=None
 for state in STATES:
  for j in range(32):
   t=(j*13%32)/17.3;phase=math.tau*j/32;speed=2 if j%4!=0 else 0;rots=np.repeat(np.eye(4)[None,:,:],len(bons),axis=0)
   for i,(k,a,side),axis in entries:rots[i]=rotation(axis,angle(sp,k,a,side,t,phase,state,speed,True))
   pose=[]
   for i,p in enumerate(parents):pose.append((local[i]@rots[i])if p<0 else pose[p]@local[i]@rots[i])
   skin=np.array(pose)@RI;skin=np.einsum('ij,bjk->bik',armworld,skin)
   fields=np.einsum('bij,vj->bvi',skin,V_arm,optimize=True);result=np.einsum('vb,bvi->vi',W,fields,optimize=True)[:,:3]*norm
   r=float(np.linalg.norm(result,axis=1).max());z=float(np.max(abs(result[:,2])));posecount+=1
   assert np.isfinite(result).all()
   if r>maxR:maxR=r;worst=(state,j)
   maxZ=max(maxZ,z)
   # Actual Blender armature evaluated geometry, all vertices not sample
   # points, independently matches vectorized result in every state.
   if j==11:
    for i,(k,a,side),axis in entries:
     pb=arm.pose.bones[names[i]];pb.rotation_mode='QUATERNION';pb.rotation_quaternion=Quaternion(axis,angle(sp,k,a,side,t,phase,state,speed,True))
    bpy.context.view_layer.update();actual=evaluated(meshes)*norm;err=float(np.max(np.linalg.norm(actual-result,axis=1)));assert err<.00015,(sp,lod,state,err);maxCross=max(maxCross,err);cross+=1
 assert posecount==320 and cross==10 and maxR<=lim+.02,(sp,lod,maxR,lim,worst)
 reference=path.parent/(path.stem+'_RuntimeMotion_FullBlenderReference.json')
 if reference.exists():
  ref=json.load(open(reference));assert ref['sha256']==hashlib.sha256(path.read_bytes()).hexdigest() and ref['poses']==320
  full_reference_error=abs(ref['maxSampledRadius']-maxR);assert full_reference_error<.00015,(sp,lod,'full original actual reference difference',full_reference_error)
 else:full_reference_error=None
 row={'OriginalFull320BlenderReferenceMaxRadiusDifferenceStuds':full_reference_error,'species':sp,'variant':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'runtimeMotionSourceSha':headhash,'poses':posecount,'states':list(STATES),'maxSampledRadius':maxR,'limitRadius':lim,'maxSampledVertical':maxZ,'recognizedBones':len(entries),'nativeStudioVerified':False,'profileNote':'Unintegrated marine art candidate; exact existing PEBBLEFIN runtime fallback for geometry benchmark only, no profile or gameplay activation','ActualFreshBlenderFullEvaluationCrossChecks':cross,'MaxAllVertexSkinMatrixVsActualBlenderDifferenceStuds':maxCross,'ExactImportedVertexWeights':len(V),'ActualImportedBoneCount':len(bons),'SkinBenchmarkMethod':'Actual imported rest matrix/weights + exact fallback rotations, 320 independent full skin poses; actual Blender armature modifier full-mesh independently matches every state at one phase.'}
 (path.parent/(path.stem+'_RuntimeMotion_Verified.json')).write_text(json.dumps(row,indent=2));print('RUNTIME VERIFIED',sp,lod,posecount,'actual Blender cross',cross,'err',maxCross,'radius',maxR,'limit',lim,flush=True)
for sp in keys:
 for lod in (0,1,2):verify(sp,lod)
