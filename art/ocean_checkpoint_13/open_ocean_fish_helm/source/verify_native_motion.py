#!/usr/bin/env python3
"""Sample actual imported skins with canonical V12 CreatureMotion angles.
Blender equivalent of actual deployed local Bone rotation rules (not native Studio).
No model/authority changes; original runtime source hash captured in output.
"""
import bpy,numpy as np, math,hashlib,json,argparse,sys
from pathlib import Path
from mathutils import Vector,Quaternion
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).parent));from build_creatures import SPEC;from verify_creatures import evaluated
import os
EXPECTED_RUNTIME_SOURCE_SHA256 = "c9ee877de0c80b6f7b79c56cd80028dbf223236bae05663195dbce5c373b1a7a"
def resolve_runtime_source():
 override=os.environ.get("TT_CREATURE_MOTION_SOURCE")
 if override:
  p=Path(override).expanduser()
  if not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=EXPECTED_RUNTIME_SOURCE_SHA256:
   raise RuntimeError("Explicit CreatureMotion source does not match the exact certified hash")
  return p.resolve()
 for parent in Path(__file__).resolve().parents:
  p=parent/"src/subcapture/CreatureMotion.luau"
  if p.is_file():
   if hashlib.sha256(p.read_bytes()).hexdigest()!=EXPECTED_RUNTIME_SOURCE_SHA256:
    raise RuntimeError("Nearest repository CreatureMotion source does not match the exact certified hash")
   return p
 raise RuntimeError("Exact CreatureMotion source absent; set TT_CREATURE_MOTION_SOURCE to the certified source file")
RUNTIME=resolve_runtime_source()
PROFILES={'PEBBLEFIN':(1.8,6,18,10),'DARTFIN':(3.1,3.5,25,7),'BRISTLEBACK':(1.3,3,12,19),'NEEDLEFIN':(2.7,4,21,8),'ANCHORJAW':(1.4,8,17,13),'GLOWGILL':(1.6,5.5,18,21),'MIREMAW':(.65,19,27,9)}
STATES={'CRUISE':(1,1),'EXHIBIT':(.63,.72),'POD':(.36,.68),'TELL':(.75,.55),'ACTIVE':(1.5,1.16),'ESCAPE':(1.48,1.28),'RECOVERY':(.55,.72),'STUNNED':(.12,.58),'HOLDING':(1.2,.78),'CAPTURE':(1.2,.78)}
def classify(n):
 if n.startswith('Spine_') and n!='Spine_01':return 'Body',int(n[-2:])-1,1
 if n.startswith('Tail_'):return 'Tail',int(n[-2:]),1
 if n.startswith('Pectoral_'):return 'Fin',1,-1 if n.endswith('L')else 1
 if n.startswith('Pelvic_'):return 'Fin',2,-1 if n.endswith('L')else 1
 if n in ('Dorsal','Anal'):return 'Fin',3,1 if n=='Dorsal'else -1
 return None
def angle(sp,k,i,side,t,phase,state,speed,reaction):
 hz,body,tail,fin=PROFILES.get(sp,PROFILES['PEBBLEFIN']);a,b=STATES[state];amp=(.55+.38*speed)*a;f=t*hz*b*math.tau+phase
 if k=='Body':bend=body*(.48+i*.14)*math.sin(f-i*.73)
 elif k=='Tail':bend=tail*(.55+i*.17)*math.sin(f-1.1-i*.78)
 else:bend=fin*side*(.25+.75*math.sin(f*1.8+i*.6))
 if state=='TELL' and sp=='DARTFIN' and k=='Tail':bend+=side*8
 elif state=='TELL' and sp=='BRISTLEBACK' and k=='Fin':bend+=side*14
 elif state=='HOLDING' and sp=='MIREMAW' and k=='Body':bend*=1.3
 if reaction and state!='STUNNED':bend+=math.sin(t*math.tau*8+i)*3
 return math.radians(max(-42,min(42,bend*amp)))
def main():
 a=argparse.ArgumentParser();a.add_argument('--species',default=','.join(PROFILES));a.add_argument('--lod',type=int,default=-1);a=a.parse_args(sys.argv[sys.argv.index('--')+1:]);h=hashlib.sha256(RUNTIME.read_bytes()).hexdigest();allrows=[]
 for sp in a.species.split(','):
  s=SPEC[sp]
  for lod in ([0,1,2]if a.lod<0 else [a.lod]):
   path=ROOT/'models'/s['key']/(s['key']+('' if not lod else '_LOD'+str(lod))+'.glb');bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and any(m.type=='ARMATURE'for m in o.modifiers)];arm.animation_data.action=None
   for track in arm.animation_data.nla_tracks:track.mute=True
   for pb in arm.pose.bones:pb.matrix_basis.identity()
   bpy.context.view_layer.update();v=evaluated(meshes);norm=s['L']/(v[:,0].max()-v[:,0].min());lim=math.hypot(s['L']*.5,s['R']);boss=s.get('boss',False);entries=[]
   for pb in arm.pose.bones:
    a0=classify(pb.name)
    if a0:axis=pb.bone.matrix_local.to_3x3().inverted_safe()@Vector((1,0,0)if a0[0]=='Fin'else (0,0,1));entries.append((pb,a0,axis.normalized()))
   maxr=maxz=maxplate=0.;poses=0;worst=None
   # 32 independent phase samples per true state, at maximum supported speed
   # plus reaction impulse. Times deliberately rotate fin (1.8) and reaction
   # phase across independently spaced values. Normal/offscreen pose used.
   for state in STATES:
    for j in range(32):
     t=(j*13%32)/17.3;phase=math.tau*j/32;speed=2 if j%4!=0 else 0
     for pb,(k,i,side),axis in entries:pb.rotation_mode='QUATERNION';pb.rotation_quaternion=Quaternion(axis,angle(sp,k,i,side,t,phase,state,speed,True))
     bpy.context.view_layer.update();v=evaluated(meshes)*norm;r=float(np.linalg.norm(v[:,[0,1]],axis=1).max()if boss else np.linalg.norm(v,axis=1).max());z=float(np.max(abs(v[:,2])));poses+=1
     assert np.isfinite(v).all();
     if r>maxr:maxr=r;worst=(state,j)
     maxz=max(maxz,z)
     if boss:
      for idx,(ex,ez)in enumerate([(11.3672727273,8.13),(-9.2509090909,5.6130629371)],1):
       actual=np.array(arm.matrix_world@arm.pose.bones['PlateAnchor_%02d'%idx].head)*norm;maxplate=max(maxplate,float(np.linalg.norm(actual-np.array([ex,0.,ez]))))
   assert maxr<=lim+.02,(sp,lod,'runtime radius',maxr,lim,worst)
   if boss:assert maxz<=10.32 and maxplate<.05,(sp,lod,'boss full body/plate',maxz,maxplate)
   row={'species':sp,'variant':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'runtimeMotionSourceSha':h,'poses':poses,'states':list(STATES),'maxSampledRadius':maxr,'limitRadius':lim,'maxSampledVertical':maxz,'plateAnchorMaxError':maxplate,'recognizedBones':len(entries),'nativeStudioVerified':False,'profileNote': 'Unintegrated visual-only species; using existing runtime fallback for geometry benchmark only' if sp not in PROFILES else 'canonical actual profile'};allrows.append(row);(path.parent/(path.stem+'_RuntimeMotion_Verified.json')).write_text(json.dumps(row,indent=2));print('RUNTIME VERIFIED',sp,lod,poses,round(maxr,4),round(lim,4),round(maxz,4),flush=True)
if __name__=='__main__':main()
