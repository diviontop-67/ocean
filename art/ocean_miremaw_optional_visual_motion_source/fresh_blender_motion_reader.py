"""Read-only in-memory Blender import and actual evaluated skinned vertex sample.
No new render, no runtime controls, no imported scripts. Only two benign newly keyed clips.
"""
import bpy, numpy as np, hashlib,json
from pathlib import Path
P=Path(__file__).resolve().parent; out={};rows=[]
for tier in ['Near','LOD1','LOD2']:
 bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene;S.render.fps=30
 raw=P/'raw'/f'Miremaw_OriginalVisual_{tier}_OptionalIdleSlowGlide.glb';bpy.ops.import_scene.gltf(filepath=str(raw));
 r=next(o for o in S.objects if o.type=='ARMATURE');assert len(r.data.bones)==18;r.data.pose_position='POSE';ad=r.animation_data
 for tr in ad.nla_tracks:tr.mute=True
 materials=[o for o in S.objects if o.type=='MESH' and o.name.startswith('Creature_Miremaw_A_')];assert len(materials)==2
 rows.append({'Tier':tier,'DerivativeSHA256':hashlib.sha256(raw.read_bytes()).hexdigest(),'Bones':len(r.data.bones),'ActualMeshes':[{'Name':o.name,'Vertices':len(o.data.vertices),'Triangles':len(o.data.polygons)}for o in materials],'AllActualImportedActionsCount':len(bpy.data.actions),'SelectedOptionalActions':[]})
 for short,dur in [('VisualIdleHover',4.8),('VisualSlowGlide',3.6)]:
  action=next(a for a in bpy.data.actions if short in a.name);ad.action=action;assert abs(action.frame_range[0])<1e-6 and abs(action.frame_range[1]-dur*30)<1e-4
  frames=list(range(0,round(dur*30)+1,round(dur*30/4)));rows[-1]['SelectedOptionalActions'].append({'ActionName':action.name,'ActualFrames':frames,'ActualFrameRange':list(action.frame_range)})
  for frame in frames:
   S.frame_set(frame);bpy.context.view_layer.update();DG=bpy.context.evaluated_depsgraph_get()
   for o in materials:
    ob=o.evaluated_get(DG);m=ob.to_mesh();arr=np.empty(len(m.vertices)*3,dtype=np.float32);m.vertices.foreach_get('co',arr);arr=arr.reshape(-1,3);mw=np.array(ob.matrix_world);world=arr@mw[:3,:3].T+mw[:3,3];out[f'{tier}_{short}_{frame}_{o.name}']=world;ob.to_mesh_clear()
 print('ACTUAL_FRESH',tier,rows[-1]['SelectedOptionalActions'],flush=True)
np.savez_compressed(P/'reports/FRESH_BLENDER_MOTION_RAW_POINTS.npz',**out)
(P/'reports/FRESH_BLENDER_MOTION_READER_INTERMEDIATE.json').write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'BlenderVersion':bpy.app.version_string,'Rows':rows},indent=2)+'\n')
