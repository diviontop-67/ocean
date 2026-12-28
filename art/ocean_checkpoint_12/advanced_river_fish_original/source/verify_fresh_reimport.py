#!/usr/bin/env python3
"""Actual clean headless GLB reimport, skin/UV/material, evaluated motion,
loop endpoint and conservative gameplay bounds. No native Studio claim."""
import bpy, math, sys, json, struct, hashlib, argparse
import numpy as np
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).parent));from build_advanced_river_fish import SPEC

def parse(path):
 b=path.read_bytes();g=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]]);return g,hashlib.sha256(b).hexdigest()
def evaluated(meshes):
 dep=bpy.context.evaluated_depsgraph_get();data=[]
 for o in meshes:
  e=o.evaluated_get(dep);m=e.to_mesh();mat=e.matrix_world;data.extend([tuple(mat@v.co)for v in m.vertices]);e.to_mesh_clear()
 return np.array(data,dtype=np.float64)
def rest_mesh(meshes):
 vs=[];faces=[]
 for o in meshes:
  u=len(vs);vs.extend([tuple(o.matrix_world@v.co)for v in o.data.vertices]);faces.extend([[u+i for i in p.vertices]for p in o.data.polygons])
 return np.array(vs),faces

def chk(ok,msg):
 if not ok:raise AssertionError(msg)
def verify(path,s):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));g,digest=parse(path);all_meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'];meshes=[o for o in all_meshes if any(mod.type=='ARMATURE'for mod in o.modifiers)];helpers=[o for o in all_meshes if o not in meshes];chk(all(o.name.startswith('Icosphere') and o.name not in {n.get('name')for n in g['nodes'] if 'mesh'in n}for o in helpers),(path,'unexpected unskinned import mesh'));chk(len(meshes)==sum(1 for n in g['nodes'] if 'mesh'in n and 'skin'in n),(path,'GLB skin mesh count mismatch'));arms=[o for o in bpy.context.scene.objects if o.type=='ARMATURE'];chk(len(arms)==1,(path,'rig count',len(arms)));arm=arms[0];chk(len(meshes)>=1,(path,'mesh count'))
 arm.animation_data_create();arm.animation_data.action=None
 for track in arm.animation_data.nla_tracks:track.mute=True
 for pb in arm.pose.bones:pb.matrix_basis.identity()
 bpy.context.view_layer.update();rest,faces=rest_mesh(meshes);chk(np.isfinite(rest).all(),'nonfinite geometry')
 measured=evaluated(meshes);chk(np.isfinite(measured).all(),'nonfinite rest skin');dims=(rest.max(axis=0)-rest.min(axis=0));L=s['L'];R=s['R'];chk((s.get('arowana') and L*.98<=dims[0]<=L*1.04)or abs(dims[0]-L)<=L*.025,(path,'wrong body extent including genuine chin barbels',dims,L));chk((s.get('tall') and dims[1]<dims[0]*.5 and dims[2]>dims[0]) or dims[0]>=max(dims[1],dims[2])*1.10,(path,'not expected longitudinal/compressed morphology'))
 # Actual original runtime will normalize by X bound. Require full animated
 # bounds on the same scaled body after clean reimport (rounding margin .01).
 norm=L/dims[0];maxallowed=math.sqrt((L*.5)**2+R**2);boss=bool(s.get('boss'));maxrad=math.sqrt((L*.5)**2+10.3**2) if boss else maxallowed
 weights=0;maxinf=0;largest=0;tri=0;maxerr=0.;bad=0;uvcount=0;animated_names=[]
 for m in meshes:
  chk(m.data.uv_layers.active is not None,(path,'missing UV'));uv=m.data.uv_layers.active.data;uvcount+=len(uv)
  for el in uv:chk(all(math.isfinite(x)and -.0001<=x<=1.0001 for x in el.uv),(path,'UV outside 0-1'))
  m.data.calc_loop_triangles();ct=len(m.data.loop_triangles);largest=max(largest,ct);tri+=ct
  for p in m.data.polygons:
   if not math.isfinite(p.area)or p.area<1e-11:bad+=1
  for v in m.data.vertices:
   w=[x.weight for x in v.groups if x.weight>1e-7];chk(1<=len(w)<=4,(path,'bad actual vertex influences',v.index,w));weights+=1;maxinf=max(maxinf,len(w));maxerr=max(maxerr,abs(sum(w)-1))
  # Native runtime rejects whole >48 recognized duplicate entries; one skin
  # mesh ordinarily, boss split across expected capped skin leaves if needed.
  chk(any(mod.type=='ARMATURE'for mod in m.modifiers),(path,'unbound mesh'))
 chk(bad==0 and maxerr<.002,(path,'degenerate/weight error',bad,maxerr));recognized=[n.name for n in arm.data.bones if n.name.startswith(('Spine_02','Spine_03','Spine_04','Spine_05','Spine_06','Spine_07','Spine_08','Tail_'))or n.name in ['Pectoral_L','Pectoral_R','Pelvic_L','Pelvic_R','Dorsal','Anal']];chk(len(recognized)*len(meshes)<=48,(path,'duplicated bone budget'))
 actions=[];maxr=0;maxvertical=0;maxxz=0;actual_bbox=[];plateErrors={}
 if boss:
  for idx,(ex,ez) in enumerate([(11.3672727273,8.13),(-9.2509090909,5.6130629371)],1):
   nm='PlateAnchor_%02d'%idx;pb=arm.pose.bones.get(nm);chk(pb is not None,(path,'missing actual plate bone',nm));pos=np.array(arm.matrix_world@pb.head)*norm;err=float(np.linalg.norm(pos-np.array([ex,0.,ez])));chk(err<.05,(path,'wrong rest plate marker',nm,pos,err));plateErrors[nm]=err
 for act in list(bpy.data.actions):
  if not any(k in act.name for k in ('Cruise','Tell','Active','Escape','Recovery','Stunned','Restraint')):continue
  arm.animation_data.action=act;start,end=map(float,act.frame_range);chk(end>start,(path,'empty action',act.name));scene=bpy.context.scene
  samples=np.unique(np.linspace(start,end,13).round(4));first=None;last=None;motion=0.;aRadius=0.;aVert=0.
  for f in samples:
   scene.frame_set(int(math.floor(f)),subframe=f-math.floor(f));bpy.context.view_layer.update();v=evaluated(meshes)*norm;chk(np.isfinite(v).all(),(path,'nonfinite pose',act.name));rad=np.linalg.norm(v[:,[0,1]],axis=1).max()if boss else np.linalg.norm(v,axis=1).max();aRadius=max(aRadius,float(rad));aVert=max(aVert,float(np.abs(v[:,2]).max()));maxr=max(maxr,aRadius);maxvertical=max(maxvertical,aVert)
   if boss:
    for idx,(ex,ez) in enumerate([(11.3672727273,8.13),(-9.2509090909,5.6130629371)],1):
     nm='PlateAnchor_%02d'%idx;pos=np.array(arm.matrix_world@arm.pose.bones[nm].head)*norm;err=float(np.linalg.norm(pos-np.array([ex,0.,ez])));chk(err<.05,(path,'animated plate displaced',act.name,nm,err));plateErrors[nm]=max(plateErrors[nm],err)
   if first is None:first=v.copy()
   motion=max(motion,float(np.linalg.norm(v-first,axis=1).max()));last=v
  delta=float(np.linalg.norm(last-first,axis=1).max());chk(delta<=max(.0002,L*0.00015),(path,'loop closure',act.name,delta));chk(motion>L*.001,(path,'no actual animated deformation',act.name,motion));chk(aRadius<=maxrad+.015,(path,'animated full body envelope',act.name,aRadius,maxrad));
  if boss:chk(aVert<=10.3+.02,(path,'boss vertical envelope',act.name,aVert))
  actions.append({'clip':act.name,'frames':[start,end],'samples':len(samples),'max_vertex_motion_studs':motion,'endpoint_delta_studs':delta,'pose_radius_studs':aRadius,'pose_vertical_half_studs':aVert})
 chk(len(actions)==7,(path,'missing actual animation clips',len(actions)));chk(largest<20000,(path,'per imported mesh strict user triangle cap',largest));chk(len(g.get('skins',[]))>=1,'no actual skin');chk(len(g.get('images',[]))>0,'no embedded images')
 row={'file':path.name,'sha256':digest,'triangles':tri,'largest_mesh':largest,'mesh_count':len(meshes),'bone_count':len(arm.data.bones),'motion_bones':recognized,'max_duplicate_motion_entries':len(recognized)*len(meshes),'weights_vertices':weights,'max_influences':maxinf,'max_weight_error':maxerr,'degenerate_faces':bad,'uv_loops':uvcount,'rest_dims_Blender_X_Y_Z':dims.tolist(),'rest_min':rest.min(axis=0).tolist(),'rest_max':rest.max(axis=0).tolist(),'actual_runtime_normalize':norm,'max_animated_radius':maxr,'canonical_radius_limit':maxrad,'max_animated_vertical_half':maxvertical,'embedded_images':len(g.get('images',[])),'animations':actions,'plateAnchorMaxError':plateErrors,'nativeStudioVerified':False,'cleanBlenderReimport':True}
 (path.parent/(path.stem+'_Verification.json')).write_text(json.dumps(row,indent=2));print('VERIFIED',path.name,tri,len(actions),'clips',len(arm.data.bones),'bones',f'{maxr:.4f}/{maxrad:.4f}',flush=True)
 return row,rest,faces

def dist(a,af,b,bf):
 bv=BVHTree.FromPolygons([Vector(v)for v in b],bf,all_triangles=True);vals=[bv.find_nearest(Vector(v))[3]for v in a];return float(np.percentile(vals,95)),float(max(vals))
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(SPEC));ap.add_argument('--lod',type=int,default=-1);args=ap.parse_args(sys.argv[sys.argv.index('--')+1:]);
 for sp in args.species.split(','):
  s=SPEC[sp];out=ROOT/'models'/s['key'];variants=[];rows=[]
  for i in ([0,1,2]if args.lod<0 else [args.lod]):
   path=out/(s['key']+(''if i==0 else '_LOD'+str(i))+'.glb');row,rest,faces=verify(path,s);rows.append(row);variants.append((rest,faces))
  if len(variants)==3:
   assert rows[0]['triangles']>rows[1]['triangles']>rows[2]['triangles'];sil=[]
   for i in (1,2):a,af=variants[0];b,bf=variants[i];p1,m1=dist(a,af,b,bf);p2,m2=dist(b,bf,a,af);sil.append({'lod':i,'near_to_lod_p95':p1,'lod_to_near_p95':p2,'max_error':max(m1,m2),'p95_fraction_length':max(p1,p2)/s['L']});chk(max(p1,p2)<.04*s['L'],(sp,'LOD silhouette deviation',sil[-1]))
   (out/(s['key']+'_AllLODs_Verified.json')).write_text(json.dumps({'species':sp,'sourceOnly':True,'variants':rows,'bidirectionalRestSurfaceDeviation':sil},indent=2));print('LOD GEOMETRY',sp,sil,flush=True)
if __name__=='__main__':main()
