#!/usr/bin/env python3
"""Clean imported GLB anatomy proof. All ordinary and boss eye faces physically share skull-rim topology, rather than separate eyeball/brow meshes; ray-visible actual geometry."""
import bpy,sys,math,json,hashlib,argparse
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
KEYS=['Fish_Swordfish_A','Fish_MahiMahi_A','Fish_AtlanticCod_A','Fish_Halibut_A','Fish_Monkfish_A','Fish_Porcupinefish_A','Fish_Boxfish_A']
def verify(p,boss):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p));arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');arm.animation_data.action=None
 for track in arm.animation_data.nla_tracks:track.mute=True
 for bone in arm.pose.bones:bone.matrix_basis.identity()
 bpy.context.view_layer.update();meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)];verts=[];faces=[];eye=set();eyeverts=set();otherverts=set()
 def key(pos):return tuple(round(float(x),5)for x in pos)
 for o in meshes:
  off=len(verts);verts.extend([o.matrix_world@v.co for v in o.data.vertices]);o.data.calc_loop_triangles();uv=o.data.uv_layers.active.data
  for tr in o.data.loop_triangles:
   f=tuple(off+i for i in tr.vertices);face_i=len(faces);faces.append(f);eyes=all(.755<=uv[l].uv.x<=.961 and .536<=uv[l].uv.y<=.742 for l in tr.loops)
   if eyes:eye.add(face_i);eyeverts.update(key(verts[i])for i in f)
   else:otherverts.update(key(verts[i])for i in f)
 row={'file':p.name,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'actualSkinnedMeshes':len(meshes),'atlasEyeTriangles':len(eye),'sharedSkullEyePositions':len(eyeverts&otherverts),'nativeStudioVerified':False}
 assert len(eye)>(60 if boss else 24) and row['sharedSkullEyePositions']>=(24 if boss else 8),(p,'eye cap still detached or missing',row)
 marks=json.loads((p.parent/(p.stem+'_stats.json')).read_text())['integratedEyeApertures'];assert len(marks)==2;bv=BVHTree.FromPolygons(verts,faces,all_triangles=True);out=[]
 positions=[Vector(q['surfacePoint'])for q in marks];flat='Halibut' in p.name
 if flat:assert all(x.z>0 for x in positions),'adult halibut requires BOTH eyes on the actual upper side'
 else:assert positions[0].y*positions[1].y<0,'ordinary bilateral species actual eyes'
 per=[[],[]];ids=[set(),set()]
 for k in eye:
  q=sum((verts[i]for i in faces[k]),Vector())/3.;ix=min(range(2),key=lambda j:(positions[j]-q).length);per[ix].append(q);ids[ix].update(key(verts[i])for i in faces[k])
 for j,mark in enumerate(marks):
  center=positions[j];n=Vector(mark['outwardNormal']).normalized();assert len(ids[j]&otherverts)>=8,(p,j,'detached eye')
  u=Vector((.08,n.y,n.z)).normalized();side=Vector((.12,0,.99))if flat else u
  qtr=Vector((.65,side.y*.75,side.z*.75));scores={}
  for label,vec in [('outward',n.copy()),('threeQuarter',qtr),('sideOrEyedTop',side.copy()),('front',Vector((1,0,.06)))]:
   vec.normalize();passed=0;samples=per[j];assert len(samples)>10
   for q in samples:
    hit,normal,idx,dist=bv.ray_cast(q+vec*25,-vec,25.25)
    if idx in eye and hit is not None and (hit-q).length<.028:passed+=1
   scores[label]={'visible':passed,'sampled':len(samples),'fraction':passed/len(samples)}
  assert scores['outward']['fraction']>.85 and scores['sideOrEyedTop']['fraction']>.60 and scores['threeQuarter']['fraction']>.60,(p,j,scores)
  out.append({'ActualEyeIndex':j,'ActualSurfacePoint':list(center),'actualPhysicalSharedSkullVertices':len(ids[j]&otherverts),'sourceBoundaryCount':mark['sharedBoundaryVertexCount'],'visibility':scores})
 row['ActualRightEyedUpperSideFlatfish']=flat
 row['eyes']=out;return row
if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('--key',default='Creature_Miremaw_A');a.add_argument('--lod',type=int,default=-1);a=a.parse_args(sys.argv[sys.argv.index('--')+1:]);rows=[]
 for k in (KEYS if a.key=='ALL'else a.key.split(',')):
  for l in ([0,1,2]if a.lod<0 else [a.lod]):
   p=ROOT/'models'/k/(k+(''if l==0 else '_LOD'+str(l))+'.glb');row=verify(p,k=='Creature_Miremaw_A');rows.append(row);(p.parent/(p.stem+'_EyeTopology_Verified.json')).write_text(json.dumps(row,indent=2));print('EYES VERIFIED',p.name,row,flush=True)
