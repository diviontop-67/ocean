"""Fresh imported weighted source-angle proof for unintegrated candidates.
Uses actual current Luau Motion.Angle fallback samples and current Rules.Fit,
not guessed new gameplay profiles or live approvals."""
from pathlib import Path
import sys,math,json,hashlib,bpy,numpy as np
from mathutils import Vector,Quaternion
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1]
sys.path.insert(0,str(Path(__file__).parent));from build_starter_fish import SPEC
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
SRC=WORK/'ocean_v12_ambient_integrated'/'src'
# ROOT is ocean_art_work/starter_fish_original; WORK is workspace.
srcMotion=SRC/'subcapture'/'CreatureMotion.luau';srcFit=SRC/'overhaul_world'/'AquariumExhibitRules.luau'
data=json.load((ROOT/'ACTUAL_CURRENT_FALLBACK_AND_TANK_FITS.json').open())
axes={'Fin':Vector((1,0,0)),'Up':Vector((0,0,1))}
def pts(meshes):
 dg=bpy.context.evaluated_depsgraph_get();out=[]
 for o in meshes:
  ev=o.evaluated_get(dg);me=ev.to_mesh();a=np.empty(len(me.vertices)*3,np.float32);me.vertices.foreach_get('co',a);cf=np.array(ev.matrix_world,np.float64);out.append(a.reshape(-1,3).astype(np.float64)@cf[:3,:3].T+cf[:3,3]);ev.to_mesh_clear()
 return np.concatenate(out)
def verify(sp,lod):
 s=SPEC[sp];name=s['key']+(''if not lod else '_LOD'+str(lod));p=ROOT/'models'/s['key']/(name+'.glb')
 fits=data['Fits'][sp][name];assert SHA(p)==fits['SHA']
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p))
 arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');arm.animation_data.action=None
 for track in arm.animation_data.nla_tracks:track.mute=True
 for b in arm.pose.bones:b.matrix_basis.identity()
 meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)]
 bpy.context.view_layer.update();v=pts(meshes);lo=v.min(axis=0);hi=v.max(axis=0);center=(lo+hi)*.5;dims=hi-lo
 source=json.load((p.parent/(p.stem+'_stats.json')).open());assert np.max(abs(dims-np.array(source['restBounds']['dimensions'])))<.002
 q0=data['Samples'][0]['Angles'];entries={}
 for name,row in q0.items():
  b=arm.pose.bones[name];a=(b.bone.matrix_local.to_3x3().inverted_safe()@axes[row['Axis']]).normalized();entries[name]=(b,a)
 assert len(entries)==12
 widest=0;vertical=0;sphere=0;exwide=0;exvert=0;excount=0;worst=None
 for pose in data['Samples']:
  for n,d in pose['Angles'].items():
   b,a=entries[n];b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion(a,d['Angle'])
  bpy.context.view_layer.update();q=pts(meshes)-center
  assert np.isfinite(q).all()
  width=float(np.linalg.norm(q[:,:2],axis=1).max());height=float(np.abs(q[:,2]).max());rad=float(np.linalg.norm(q,axis=1).max())
  widest=max(widest,width);vertical=max(vertical,height)
  if rad>sphere:sphere=rad;worst=pose['State']
  if pose['State']=='EXHIBIT':exwide=max(exwide,width);exvert=max(exvert,height);excount+=1
 limits=math.hypot(s['L']*.5,s['R']);assert sphere<=limits+.05,(sp,lod,sphere,limits,worst)
 # For each fit, independent arbitrary route heading and all sampled weighted
 # exhibit articulation: horizontal circle encloses either heading, plus
 # complete independent X/Z orbit and Y bob. Report measured positive margin,
 # with a separate .02-stud extra sampling reserve, not a native proof.
 cases={}
 for size,f in fits['Fits'].items():
  sc=f['Scale'];margin=[f['HalfX']-f['RadiusX']-exwide*sc-.02,f['HalfY']-f['RadiusY']-exvert*sc-.02,f['HalfZ']-f['RadiusZ']-exwide*sc-.02]
  assert min(margin)>0,(sp,lod,size,margin)
  cases[size]={'ExactActualLuauFit':f,'SampledPoseIndependentOrbitMarginWithExtraReserveXYZ':margin}
 result={'SourceOnly':True,'NativeStudioVerified':False,'ProposedSpeciesId':sp,'Variant':p.name,'SHA256':SHA(p),'CurrentMotionSourceSHA256':SHA(srcMotion),'CurrentFitSourceSHA256':SHA(srcFit),'ActualSourceFallbackProfile':'PEBBLEFIN (unintegrated new IDs; no proposed live stats)','CurrentSourceSampleSHA256':SHA(ROOT/'ACTUAL_CURRENT_FALLBACK_AND_TANK_FITS.json'),'ActualWeightedPoses':len(data['Samples']),'ActualExhibitWeightedPoses':excount,'RecognizedActualMotionBones':len(entries),'ActualRestDimsRobloxXYZ':[float(dims[0]),float(dims[2]),float(dims[1])],'ActualMaxAllStateHorizontalRadius':widest,'ActualMaxAllStateHalfHeight':vertical,'ActualMaxAllStateSphereRadius':sphere,'ArtistProposedEnvelopeLimit':limits,'WorstState':worst,'ActualExhibitHorizontalRadius':exwide,'ActualExhibitHalfHeight':exvert,'StarterTankCases':cases}
 (p.parent/(p.stem+'_CurrentMotionFit_Verified.json')).write_text(json.dumps(result,indent=2)+'\n')
 print('ACTUAL_WEIGHTED_STARTER_FIT',sp,lod,len(data['Samples']),excount,round(sphere,4),min(min(r['SampledPoseIndependentOrbitMarginWithExtraReserveXYZ'])for r in cases.values()),flush=True)
 return result
if __name__=='__main__':
 ids=sys.argv[sys.argv.index('--')+1].split(',') if '--'in sys.argv else list(SPEC)
 for sp in ids:
  for lod in range(3):verify(sp,lod)
