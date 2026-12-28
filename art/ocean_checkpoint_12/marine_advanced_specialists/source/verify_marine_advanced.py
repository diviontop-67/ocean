#!/usr/bin/env python3
"""Actual fresh GLB anatomy and weighted pose verification, no runtime fit claim.
Broad ray and upright seahorse intentionally do not normalize by ordinary fish
X length. Artist bounds are measured, not authoritative collision/capture fit."""
from pathlib import Path
import bpy,sys,math,json,hashlib,struct,argparse,numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_marine_advanced import S
import verify_creatures as vc
P=Path(__file__).resolve().parents[1];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def parse(p):
 b=p.read_bytes();mg,ver,n=struct.unpack_from('<4sII',b);assert mg==b'glTF'and ver==2 and n==len(b);q,k=struct.unpack_from('<I4s',b,12);assert k==b'JSON';return json.loads(b[20:20+q])
def check(p,key,s,lod):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));g=parse(p)
 arms=[o for o in bpy.context.scene.objects if o.type=='ARMATURE'];assert len(arms)==1
 arm=arms[0];meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'and any(md.type=='ARMATURE'for md in o.modifiers)];assert len(meshes)==sum('skin'in n and 'mesh'in n for n in g['nodes'])==1
 arm.animation_data.action=None
 for t in arm.animation_data.nla_tracks:t.mute=True
 for bone in arm.pose.bones:bone.matrix_basis.identity()
 bpy.context.view_layer.update();rest,faces=vc.rest_mesh(meshes);evaluated=vc.evaluated(meshes);assert np.isfinite(rest).all()and np.isfinite(evaluated).all();assert np.max(np.abs(rest-evaluated))<.0001
 st=json.loads((p.parent/(p.stem+'_stats.json')).read_text());L=s['L'];dim=np.ptp(rest,axis=0);assert np.max(np.abs(dim-st['RestDimensions']))<.00004,(p,dim,st['RestDimensions'])
 bones=set(b.name for b in arm.data.bones);assert bones==set(st['AuthoredBoneNames']) and {'Head','Spine_01','Spine_02','Spine_03','Spine_04','Tail_01','Tail_02','Tail_03','Pectoral_L','Pectoral_R'}<=bones
 assert len(g['materials'])==len(g['images'])==len(g['skins'])==1 and 'baseColorTexture'in g['materials'][0]['pbrMetallicRoughness'] and 'normalTexture'not in g['materials'][0] and 'metallicRoughnessTexture'not in g['materials'][0]['pbrMetallicRoughness']
 tri=0;maxtri=0;weights=0;maxerr=0;maxinf=0;verts=[];fs=[];eye=set();eyeVerts=set();otherVerts=set();uvloops=0;goldTri=0
 ptkey=lambda v:tuple(round(float(x),5)for x in v)
 for m in meshes:
  m.data.calc_loop_triangles();tri+=len(m.data.loop_triangles);maxtri=max(maxtri,len(m.data.loop_triangles));assert all(math.isfinite(t.area)and t.area>1.e-11 for t in m.data.polygons)
  for v in m.data.vertices:
   w=[a.weight for a in v.groups if a.weight>1.e-7];assert 1<=len(w)<=4 and abs(sum(w)-1)<.002
   maxerr=max(maxerr,abs(sum(w)-1));maxinf=max(maxinf,len(w));weights+=1
  uv=m.data.uv_layers.active.data;uvloops+=len(uv);assert all(all(math.isfinite(x)and -.0001<=x<=1.0001 for x in u.uv)for u in uv)
  offset=len(verts);verts.extend([m.matrix_world@v.co for v in m.data.vertices])
  for tr in m.data.loop_triangles:
   f=tuple(offset+i for i in tr.vertices);index=len(fs);fs.append(f);iseye=all(.755<=uv[l].uv.x<=.961 and .536<=uv[l].uv.y<=.742 for l in tr.loops)
   if iseye:eye.add(index);eyeVerts.update(ptkey(verts[i])for i in f)
   else:otherVerts.update(ptkey(verts[i])for i in f)
   if all(abs(uv[l].uv.x-.87)<.03 and uv[l].uv.y>.905 for l in tr.loops):goldTri+=1
 assert maxtri<20000 and tri==st['triangles'] and len(eye)>24 and len(eyeVerts&otherVerts)>=8
 bv=BVHTree.FromPolygons(verts,fs,all_triangles=True);eyeProof=[]
 for mark in st['IntegratedEyes']:
  n=Vector(mark['OutwardNormal']).normalized();center=Vector(mark['SurfacePoint']);sgn=1 if center.y>0 else -1;qs=[sum((verts[i]for i in fs[k]),Vector())/3 for k in eye if sum(verts[i].y for i in fs[k])*sgn>0];assert len(qs)>12
  hitCount=0
  for q in qs:
   point,_,idx,_=bv.ray_cast(q+n*L*3,-n,L*3+.02)
   if point is not None and idx in eye and (point-q).length<.005*L:hitCount+=1
  assert hitCount/len(qs)>.84,(p,'actual outward eye visibility',hitCount,len(qs));eyeProof.append({'SourceBoundary':mark['BoundarySharedVertices'],'ActualVisibleTriangles':hitCount,'ActualEyeTriangles':len(qs),'Center':list(center)})
 # Anatomy checks based on actual imported vertices, not intended profile.
 if key=='Hammerhead':
  head=rest[rest[:,0]>.39*L];body=rest[(rest[:,0]<.33*L)&(rest[:,0]>.295*L)&(abs(rest[:,2])<.055*L)]
  assert np.ptp(head[:,1])>.33*L and np.ptp(head[:,2])<.11*L and np.ptp(head[:,1])>2.3*np.ptp(body[:,1]),(key,np.ptp(head,axis=0),np.ptp(body,axis=0))
  assert min(abs(e['Center'][1])for e in eyeProof)>.14*L and 'DorsalRear'in bones
 elif key=='LeopardShark':assert dim[2]<.29*L and .29*L<dim[1]<.42*L and 'DorsalRear'in bones
 elif key=='MantaRay':
  assert dim[1]>1.15*L and dim[1]>6*dim[2] and {'Cephalic_L','Cephalic_R'}<=bones and 'DorsalRear'not in bones
  assert len(rest[(abs(rest[:,1])>.51*L)])>12
 elif key=='BluefinTuna':assert dim[2]>.38*L and 'DorsalRear'in bones and goldTri>=60
 elif key=='Barracuda':assert dim[2]<.29*L and dim[1]<.25*L and 'DorsalRear'in bones
 elif key=='ReefGrouper':assert dim[2]>.41*L and dim[1]>.30*L and 'Dorsal'in bones
 elif key=='Seahorse':
  assert dim[2]>dim[0]*1.7 and dim[1]<dim[0]*.43 and 'Pelvic_L'not in bones and 'Pelvic_R'not in bones
  # Back-facing actual dorsal and rising tail endpoint via actual bone rest.
  assert arm.data.bones['Dorsal'].tail_local.x<arm.data.bones['Dorsal'].head_local.x
  assert arm.data.bones['Tail_03'].tail_local.z>arm.data.bones['Tail_01'].head_local.z
 actions=[];maxrad=0;poseMin=np.ones(3)*np.inf;poseMax=-poseMin
 for act in list(bpy.data.actions):
  if not any(('_'+s)in act.name for s in ('Cruise','Tell','Active','Escape','Recovery','Stunned','Restraint')):continue
  arm.animation_data.action=act;lo,hi=map(float,act.frame_range);assert hi>lo
  before=None;mot=0
  for f in np.linspace(lo,hi,17):
   bpy.context.scene.frame_set(int(math.floor(f)),subframe=f-math.floor(f));bpy.context.view_layer.update();v=vc.evaluated(meshes);assert np.isfinite(v).all()
   if before is None:before=v.copy()
   mot=max(mot,float(np.linalg.norm(v-before,axis=1).max()));maxrad=max(maxrad,float(np.linalg.norm(v,axis=1).max()));poseMin=np.minimum(poseMin,v.min(axis=0));poseMax=np.maximum(poseMax,v.max(axis=0))
  delta=float(np.linalg.norm(v-before,axis=1).max());assert delta<max(.0002,.00015*L)and mot>.001*L,(p,act.name,delta,mot)
  actions.append({'Clip':act.name,'FrameRange':[lo,hi],'ActualWeightedSamples':17,'MaxVertexMotion':mot,'EndpointDelta':delta})
 assert len(actions)==7,(p,[a.name for a in bpy.data.actions],actions)
 row={'File':p.name,'SHA256':sha(p),'Tier':lod,'ActualTriangles':tri,'MaxSingleMeshTriangles':maxtri,'RealSkinCount':1,'ActualBoneNames':sorted(bones),'UVLoops':uvloops,'WeightedVertices':weights,'MaxInfluences':maxinf,'MaxWeightError':maxerr,'ActualRestDimensions':dim.tolist(),'RawRestMin':rest.min(axis=0).tolist(),'RawRestMax':rest.max(axis=0).tolist(),'EyeSharedSkullPositions':len(eyeVerts&otherVerts),'EyeTopology':eyeProof,'ActualGoldFinletTri':goldTri if key=='BluefinTuna'else None,'ActualAnimatedMin':poseMin.tolist(),'ActualAnimatedMax':poseMax.tolist(),'ActualWeightedPoseRadius':maxrad,'Clips':actions,'SourceOnly':True,'NativeVerified':False,'NoRuntimeFitClaim':True}
 (p.parent/(p.stem+'_ActualFreshVerification.json')).write_text(json.dumps(row,indent=2));return row,rest,faces
def main():
 cli=argparse.ArgumentParser();cli.add_argument('--species',default=','.join(S));a=cli.parse_args(sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else[]);allr=[]
 for k in a.species.split(','):
  s=S[k];d=P/'models'/s['key'];rs=[];geom=[]
  for lod in (0,1,2):
   p=d/(s['key']+(''if lod==0 else '_LOD'+str(lod))+'.glb');row,v,f=check(p,k,s,lod);rs.append(row);geom.append((v,f));print('MARINE FRESH VERIFIED',k,lod,row['ActualTriangles'],row['EyeSharedSkullPositions'],flush=True)
  assert rs[0]['ActualTriangles']>rs[1]['ActualTriangles']>rs[2]['ActualTriangles'];lodproof=[]
  for i in (1,2):
   v,f=geom[0];w,g=geom[i];p1,m1=vc.dist(v,f,w,g);p2,m2=vc.dist(w,g,v,f);assert max(p1,p2)<.04*s['L'],(k,i,p1,p2)
   lodproof.append({'Tier':i,'NearToFarP95':p1,'FarToNearP95':p2,'MaxError':max(m1,m2)})
  full={'Key':s['key'],'Species':k,'CommonName':s['common'],'Variants':rs,'ActualBidirectionalLODSurface':lodproof,'SourceOnly':True,'NativeVerified':False};(d/(s['key']+'_AllThreeActualVerification.json')).write_text(json.dumps(full,indent=2));allr.append(full)
 out=P/'reports';out.mkdir(exist_ok=True);(out/'MARINE_ADVANCED_ACTUAL_SOURCE_PROOF.json').write_text(json.dumps({'Species':allr,'ActualRawGLBs':len(allr)*3,'ActualLoops':len(allr)*21,'WeightedPoseSamples':len(allr)*21*17,'SourceOnly':True,'NativeVerified':False},indent=2));print('ALL MARINE FRESH VERIFIED',len(allr),flush=True)
if __name__=='__main__':main()
