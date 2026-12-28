"""Final actual authored rich scene, source-admitted reviewed camera views.
Retains original terrain GLBs/art, source-based local optical beam endpoints,
and actual per-view noncatchable existing school simulation. Never native.
"""
import bpy,math,json,hashlib,sys
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent;S=bpy.context.scene
N=json.loads((P/'natural_clusters_final.json').read_text());V=json.loads((P/'rich_render_views_final.json').read_text());E=json.loads((P/'actual_ambient_final_render_snapshots.json').read_text());Opt=json.loads((P/'FinalReviewOpticalRayPaths.json').read_text())
ind=WORK.parent/'ocean_import_readiness'/'FinalFoliageCompositionIndependentSourceValidation.json';independent=json.loads(ind.read_text())
assert independent['NaturalSHA256']==hashlib.sha256((P/'natural_clusters_final.json').read_bytes()).hexdigest() and independent['ScenicSHA256']==hashlib.sha256((P/'scenic_composition_final.json').read_bytes()).hexdigest() and not independent['Findings']
blocked={q['Id'] for q in independent['SchoolChecks'] if not q['Optional'] and q['Status']=='SuppressOnlyAfterMatchingTerrainAdmission'}
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
def B(p):return Vector((p[0],-p[2],p[1]))
def fromB(p):return [p.x,p.z,-p.y]
# Only the independently identified optional one plant, not any original
# terrain/site/model. Correct current rich static scene in memory.
for o in list(bpy.data.objects):
 if o.name.startswith('NaturalGroup_14_Part3__'):bpy.data.objects.remove(o,do_unlink=True)
 elif o.get('PlacementKind')=='ActualCurrentCarrierScalePreview':o.hide_render=True;o.hide_viewport=True
bpy.context.view_layer.update()
actual=[]
for p in N['Placements']:
 q=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.name.startswith(p['Id']+'__')]
 assert q and all(o.get('ActualSourceTemplate')==p['Template'] for o in q)
 v=[o.matrix_world@a.co for o in q for a in o.data.vertices];x,y,z=p['Position'];r=max(math.hypot(a.x-x,-a.y-z) for a in v);h=max(a.z-y for a in v)
 assert r<=p['Radius']+.002 and h<=p['Height']+.002
 actual.append({'Id':p['Id'],'Template':p['Template'],'WorldPosition':p['Position'],'YawDeg':p['YawDeg'],'Scale':p['Scale'],'ActualMeshParts':len(q),'ActualRadius':r,'ActualHeightRelative':h})
assert len(actual)==len(N['Placements'])
for m in N['AssetMetadata'].values():assert hashlib.sha256((WORK/m['Path']).read_bytes()).hexdigest()==m['SHA256']
# Actual native-designed textured Beam analogue. Source ray candidates use
# exact canonical WorldOpticsRules/Grid; actual Blender raycast terminates
# every path against the real proposed visible terrain/art.
def coll(name):
 c=bpy.data.collections.get(name)
 if not c:c=bpy.data.collections.new(name);S.collection.children.link(c)
 return c
F=coll('13_PerCameraSourceAmbientFish_RenderOnly');R=coll('14_ActualSourceOpticalRayPreviewOnly')
rayTexPath=WORK.parent/'ocean_v12_static_art_candidate'/'assets'/'models'/'overhaul_world'/'vfx_textures'/'FX_GodRay_Gradient.png'
rayTex=bpy.data.images.get('PreviewOnly_ActualSourceGodRayGradient')
if not rayTex:rayTex=bpy.data.images.load(str(rayTexPath),check_existing=False);rayTex.name='PreviewOnly_ActualSourceGodRayGradient';rayTex.pack()
def beam_material(q):
 m=bpy.data.materials.new('ActualSourceGodRayPreview_'+str(q['Id']));m.use_nodes=True;nt=m.node_tree;nd=nt.nodes;nd.clear();links=nt.links
 uv=nd.new('ShaderNodeTexCoord');im=nd.new('ShaderNodeTexImage');im.image=rayTex;im.extension='CLIP';links.new(uv.outputs['UV'],im.inputs['Vector'])
 sep=nd.new('ShaderNodeSeparateXYZ');links.new(uv.outputs['UV'],sep.inputs[0])
 fall=nd.new('ShaderNodeValToRGB');links.new(sep.outputs['X'],fall.inputs[0]);r=fall.color_ramp;r.elements[0].position=0;r.elements[0].color=(.01,.01,.01,1);r.elements[1].position=1;r.elements[1].color=(0,0,0,1);r.elements.new(.2).color=(q['BodyOpacity'],)*3+(1,);r.elements.new(.70).color=(q['EndOpacity'],)*3+(1,)
 mul=nd.new('ShaderNodeMath');mul.operation='MULTIPLY';links.new(fall.outputs['Color'],mul.inputs[0]);links.new(im.outputs['Alpha'],mul.inputs[1])
 tint=nd.new('ShaderNodeValToRGB');links.new(sep.outputs['X'],tint.inputs[0]);tint.color_ramp.elements[0].color=(.47,.80,.79,1);tint.color_ramp.elements[1].color=(.21,.59,.68,1)
 emi=nd.new('ShaderNodeEmission');links.new(tint.outputs[0],emi.inputs['Color']);emi.inputs['Strength'].default_value=q['Brightness']*.90
 trans=nd.new('ShaderNodeBsdfTransparent');mix=nd.new('ShaderNodeMixShader');links.new(mul.outputs[0],mix.inputs[0]);links.new(trans.outputs[0],mix.inputs[1]);links.new(emi.outputs[0],mix.inputs[2]);out=nd.new('ShaderNodeOutputMaterial');links.new(mix.outputs[0],out.inputs[0])
 return m
def optical_view(view):
 rule=next(x for x in Opt['Views'] if x['View']==view['Name'])
 dg=bpy.context.evaluated_depsgraph_get();cam=B(view['Camera']);desc=[]
 for q in rule['SourceRayPaths']:
  a,b=B(q['Top']),B(q['Bottom']);d=b-a;length=d.length;dr=d.normalized()
  hit,loc,normal,i,ob,mat=S.ray_cast(dg,a,dr,distance=length)
  if hit:length=max(0,(loc-a).dot(dr)-.13);b=a+dr*length
  if length<=2:continue
  cross=dr.cross((cam-(a+b)*.5).normalized())
  if cross.length<.01:continue
  side=cross.normalized()
  verts=[a+side*q['WidthTop']*.5,a-side*q['WidthTop']*.5,b-side*q['WidthBottom']*.5,b+side*q['WidthBottom']*.5]
  # Rotating source Beam.FaceCamera, actual Beam width and opacity.
  mesh=bpy.data.meshes.new('SourceOpticalBeamQuad');mesh.from_pydata(verts,[],[(0,1,2,3)]);mesh.update();uv=mesh.uv_layers.new(name='SourceBeamUV')
  for li,uv0 in enumerate(((0,0),(0,1),(1,1),(1,0))):uv.data[li].uv=uv0
  o=bpy.data.objects.new('ActualSourceBeam_'+str(q['Id']),mesh);R.objects.link(o)
  for prop in ('visible_shadow','visible_diffuse','visible_glossy','visible_transmission','visible_volume_scatter'):
   if hasattr(o,prop):setattr(o,prop,False)
  mesh.materials.append(beam_material(q));o['RenderOnlyOriginalNativeOpticalDesign']=True
  desc.append((o,{'SourceId':q['Id'],'ClippedActualTop':fromB(a),'ClippedActualBottom':fromB(b),'ClippedLength':length,'ActualMeshHit':ob.name if hit else None}))
 return desc
# Genuine source model LOD2 rest snapshot with exact deterministic world CFrame
# basis and true bounding-box centering, no importer Icosphere helper.
sceneData={x['Name']:x for x in E['Scenes']};cache={}
def fish_parts(key):
 if key in cache:return cache[key]
 m=V['AmbientModelBounds'][key];path=WORK/m['Path'];assert hashlib.sha256(path.read_bytes()).hexdigest()==m['Sha256']
 previous=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path));imported=[o for o in bpy.data.objects if o not in previous]
 for o in imported:
  if o.type=='ARMATURE':o.data.pose_position='REST';o.animation_data_clear()
 bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();rows=[]
 for o in imported:
  if o.type=='MESH' and any(x.type=='ARMATURE' for x in o.modifiers):
   mesh=bpy.data.meshes.new_from_object(o.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
   assert list(mesh.materials)==list(o.data.materials) and len(mesh.uv_layers)==len(o.data.uv_layers)
   rows.append((mesh,o.matrix_world.copy(),o.name))
 for o in imported:bpy.data.objects.remove(o,do_unlink=True)
 assert len(rows)==1 and 'Icosphere' not in rows[0][2]
 coords=[t@v.co for mesh,t,n in rows for v in mesh.vertices]
 lo=Vector([min(v[i] for v in coords) for i in range(3)]);hi=Vector([max(v[i] for v in coords) for i in range(3)]);dim=hi-lo;expected=(m['SizeRoblox'][0],m['SizeRoblox'][2],m['SizeRoblox'][1])
 assert max(abs(dim[i]-expected[i]) for i in range(3))<.003
 cache[key]=(rows,(lo+hi)*.5);return cache[key]
def ambient_view(view):
 data=sceneData[view['Name']];allowed={g['Id'] for g in data['Groups'] if g['Id'] not in blocked};vis=[];groups=set()
 for p in data['Fish']:
  sid=p['Id'].rsplit('_',1)[0]
  if sid not in allowed:continue
  rows,ctr=fish_parts(p['Template']);x=B(p['Right']);y=B([-q for q in p['Z']]);z=B(p['Up']);rot=Matrix(((x.x,y.x,z.x),(x.y,y.y,z.y),(x.z,y.z,z.z))).to_4x4()
  trans=Matrix.Translation(B(p['Position']))@rot@Matrix.Scale(p['Scale'],4)@Matrix.Translation(-ctr)
  for mesh,local,name in rows:
   o=bpy.data.objects.new(p['Id']+'__'+name,mesh);F.objects.link(o);o.matrix_world=trans@local;o['ActualSourceTemplate']=p['Template'];o['PlacementKind']='ActualExistingSourceAmbientSchool_RenderOnly';vis.append(o)
  groups.add(sid)
 assert len(groups)<=3 and len(vis)==len(groups)*6
 return vis,sorted(groups)
# Adjust only existing preview world node graph and real source light
# directions, keeping final published/imported art files untouched.
world=S.world;bg=world.node_tree.nodes['Background'];ramp=next(q for q in world.node_tree.nodes if q.bl_idname=='ShaderNodeValToRGB')
mr=next(q for q in world.node_tree.nodes if q.bl_idname=='ShaderNodeMapRange');mr.inputs['From Min'].default_value=-.25;mr.inputs['From Max'].default_value=.32;mr.inputs['To Min'].default_value=1;mr.inputs['To Max'].default_value=0
sun=bpy.data.objects['Filtered blue overhead'];sun.rotation_euler=(-B(Opt['SunDirectionWorld']).normalized()).to_track_quat('-Z','Y').to_euler();sun.data.angle=math.radians(12)
mix=next(q for q in S.node_tree.nodes if q.bl_idname=='CompositorNodeMixRGB');mt=next(q for q in S.node_tree.nodes if q.bl_idname=='CompositorNodeMath');glare=next(q for q in S.node_tree.nodes if q.bl_idname=='CompositorNodeGlare')
styles={
 'SunlitShelf':(.38,2.60,(.86,.96,1),.38,(.004,.045,.13,1),(.045,.27,.40,1),(.009,.115,.26,1),.40,165,13500,(1,.91,.75),9200),
 'Rootmaze':(.35,2.0,(.73,.90,1),.35,(.003,.030,.105,1),(.025,.20,.32,1),(.007,.080,.20,1),.46,164,15000,(.94,.93,.79),8500),
 'DeepGrotto':(.38,.96,(.46,.72,1),.27,(.002,.014,.055,1),(.008,.084,.185,1),(.005,.049,.145,1),.49,145,14000,(.65,.84,1),8200),
 'SaltglassReach':(.27,2.43,(.81,.95,1),.35,(.006,.052,.155,1),(.038,.265,.38,1),(.009,.13,.29,1),.43,164,11800,(1,.90,.72),8500)}
def light(name,a,b,e,c,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=e;d.color=c;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);S.collection.objects.link(o);o.location=B(a);o.rotation_euler=(B(b)-o.location).to_track_quat('-Z','Y').to_euler();return o
def apply(view):
 e,s,c,w,low,high,fog,gain,depth,energy,warm,rim=styles[view['Zone']]
 S.view_settings.exposure=e;sun.data.energy=s;sun.data.color=c;bg.inputs['Strength'].default_value=w;ramp.color_ramp.elements[0].color=low;ramp.color_ramp.elements[1].color=high;mix.inputs[2].default_value=fog;mt.inputs[1].default_value=gain;S.world.mist_settings.start=8;S.world.mist_settings.depth=depth;glare.threshold=1.0 if view['Zone']=='DeepGrotto' else 1.5
 a=view['Camera'];t=view['Target']
 return [light('ActualReviewWarmLocalKey',(a[0]-12,a[1]+16,a[2]-8),t,energy,warm,23),light('ActualReviewCyanRim',(t[0]+15,t[1]+18,t[2]+12),t,rim,(.45,.81,1),23)]
# Save one corrected portable actual source rich scene with all final camera
# positions. Suppress Blender's large auto backup; base preview is retained.
for view in V['Views']:
 key='FinalView_'+view['Name'];cam=bpy.data.objects.get(key)
 if not cam:
  d=bpy.data.cameras.new(key);cam=bpy.data.objects.new(key,d);S.collection.objects.link(cam)
 cam.location=B(view['Camera']);cam.rotation_euler=(B(view['Target'])-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=view['Lens'];cam.data.clip_start=.12;cam.data.clip_end=1300
S.camera=bpy.data.objects['FinalView_Saltglass_LivingReef'];lights=apply(next(v for v in V['Views'] if v['Name']=='Saltglass_LivingReef'))
# Do not keep any view-specific ambient/beam/temporary lights as fake static world entities.
for o in lights:bpy.data.objects.remove(o,do_unlink=True)
S['TT_ExactFinalNaturalPlanSHA256']=independent['NaturalSHA256'];S['TT_ActualFinalScenicPlanSHA256']=independent['ScenicSHA256'];S['TT_LiveGameNotVerified']=True
if '--save' in args:
 bpy.context.preferences.filepaths.save_version=0
 bpy.ops.file.pack_all()
 bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'exports'/'Integrated_OceanArtPreview_Rich.blend'))
# Internal probes or final approved individual actual PNGs.
file=OUT/'exports'/'Rich_Final_ReviewManifest.json'
report={'FinalNaturalPlanSHA256':independent['NaturalSHA256'],'FinalScenicPlanSHA256':independent['ScenicSHA256'],'ActualFinalNaturalPlacementMeshBounds':actual,'IndependentSchoolProofSHA256':hashlib.sha256(ind.read_bytes()).hexdigest(),'SuppressedOnlyInProspectiveArtPreview':sorted(blocked),'NoLiveBehaviorChange':True,'OriginalSourceOpticalTextureSHA256':hashlib.sha256(rayTexPath.read_bytes()).hexdigest(),'Views':[]}
if file.exists():
 prev=json.loads(file.read_text())
 if prev.get('FinalNaturalPlanSHA256')==report['FinalNaturalPlanSHA256']:report['Views']=prev.get('Views',[])
names=['Sunlit_AncientTerrace','Sunlit_ArchGarden','Rootmaze_AncientWestArch','DeepGrotto_LuminousGeode','Saltglass_LivingReef']
if '--living' in args:names=['Sunlit_LivingShelf']
if '--salt-only' in args:names=['Saltglass_LivingReef']
if '--deep-salt' in args:names=['DeepGrotto_LuminousGeode','Saltglass_LivingReef']
if '--final-four' in args:names=['Sunlit_AncientTerrace','Rootmaze_AncientWestArch','DeepGrotto_LuminousGeode','Saltglass_LivingReef']
if '--sunlit-arch-final' in args:names=['Sunlit_ArchGarden']
if '--sunlit-root' in args:names=['Sunlit_AncientTerrace','Sunlit_ArchGarden','Rootmaze_AncientWestArch']
if '--sunlit-root-final' in args:names=['Sunlit_ArchGarden','Rootmaze_AncientWestArch']
full='--full' in args
for view in V['Views']:
 if view['Name'] not in names:continue
 name=view['Name'];S.camera=bpy.data.objects['FinalView_'+name];lights=apply(view)
 # Source ambient poses original existing only; beam rays use actual
 # proposed scene clipping and original source alpha texture.
 rays=optical_view(view);fish,groups=ambient_view(view)
 S.cycles.samples=48 if full else 18;S.cycles.adaptive_threshold=.02 if full else .055;S.render.resolution_x=1152 if full else 800;S.render.resolution_y=648 if full else 450
 filename=('Ocean_Final_' if full else 'Ocean_CameraProof_')+name+'.png';fp=OUT/'preview'/filename;S.render.filepath=str(fp)
 bpy.ops.render.render(write_still=True)
 row={'View':name,'Path':str(fp),'FileSHA256':hashlib.sha256(fp.read_bytes()).hexdigest(),'Camera':view['Camera'],'Actor':view['Actor'],'Target':view['Target'],'Frame':view['Frame'],'ExistingSourceVisualSchoolGroups':groups,'ExistingSourceVisualFishCount':len(fish),'OriginalOpticalRenderOnlyClippedRayPaths':[r for _,r in rays],'Lens':view['Lens'],'FinalHighRes':full,'SourcePoseProof':view.get('ActualSourceLocalApproach'),'Note':'Actual Blender art preview of existing and proposed geometry/optics; not Roblox Studio or active native gameplay.'}
 report['Views']=[q for q in report['Views'] if not(q['View']==name and q['FinalHighRes']==full)]+[row]
 file.write_text(json.dumps(report,indent=2))
 for o in fish+lights+[o for o,_ in rays]:bpy.data.objects.remove(o,do_unlink=True)
 print('ACTUAL REVIEW RENDER DONE',name,'source school',groups,'actual clipped optics',len(rays),'high res',full,flush=True)
