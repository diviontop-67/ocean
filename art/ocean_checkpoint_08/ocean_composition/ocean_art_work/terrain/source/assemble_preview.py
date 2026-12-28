"""Preview assembly uses actual team-produced source GLBs, exact canonical
placements, and optional measured decorative terrace offsets. No game writes.
Load final Full_OceanTerrain.blend first; run -- --root-only for early review.
"""
import bpy,math,json,hashlib,sys,random,re
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parent; OUT=P.parent; WORK=OUT.parent
W=json.loads((P/'canonical_world.json').read_text());PLAN=json.loads((P/'terrain_plan.json').read_text())
argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
ROOT_ONLY='--root-only' in argv; ALL='--all' in argv; SAVE='--save' in argv
scene=bpy.context.scene
def B(x,y,z):return Vector((x,-z,y))
def coord(p):return p['X'],p['Y'],p['Z']
def newcol(name):
 c=bpy.data.collections.new(name);scene.collection.children.link(c);return c
C=newcol('09_ACTUAL_Canonical_Habitats_Preview');D=newcol('10_PROPOSED_Terrace_Decor_Preview');F=newcol('11_ACTUAL_Creature_Scale_Preview')
Reef=WORK/'reef_and_lighting'/'models';Hatch=WORK/'landmarks_and_capture'/'assets';Own=OUT/'exports'
# Only verified keys explicitly frozen by owning agents for root-only,
# never use old redraw candidates accidentally.
early={'Habitat_ShelfGarden_A','Habitat_FreshReeds_A','Habitat_RootBed_A','Habitat_ReefGarden_A','Habitat_SeaKelp_A'}
flora_manifest=json.loads((WORK/'reef_and_lighting'/'reef_import_manifest.json').read_text())
meta={a['Key']:a for a in flora_manifest['Assets']}
hatch_names={'Habitat_FreshRootArch_A','Habitat_GrottoArch_A','Habitat_RootOverhang_A','Habitat_SeaArch_A','Habitat_FreshLog_A','Habitat_ResearchMarker_A','Distant_Leviathan_Fossil_A','SaltglassGateArch'}
cache={};loads={};placements=[]
def file_for(key,lod=False):
 suf='_LOD1' if lod else ''
 if key.startswith('Landmark_'):p=WORK/'undersea_architecture'/'models'/(key+suf+'.glb')
 elif key.startswith('Terrain_Scenic_'):p=Own.parent/'scenic_kit'/'models'/(key+suf+'.glb')
 elif key in ('MANTA_02','GUPPY_01'):p=WORK/'submarine_fleet_stylized'/'delivery'/key/(key+'.glb')
 elif key=='Ambient_Jellyfish_A':p=WORK/'reef_and_lighting'/'optional_jellyfish'/(key+suf+'.glb')
 elif key=='Habitat_FreshBoulder_A':p=Own/(key+suf+'.glb')
 elif key in hatch_names:p=Hatch/(key+suf+'.glb')
 elif key.startswith('Fish_'):p=WORK/'creatures'/'models'/key/(key+suf+'.glb')
 else:
  if ROOT_ONLY and key not in early:return None
  p=Reef/(key+suf+'.glb')
 return p if p.is_file() else None
def get_parts(key,lod=False):
 k=key+('_LOD1' if lod else '')
 if k in cache:return cache[k]
 p=file_for(key,lod)
 if p is None:
  cache[k]=[];return []
 before=set(bpy.data.objects)
 bpy.ops.import_scene.gltf(filepath=str(p))
 imported=[o for o in bpy.data.objects if o not in before]
 bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
 rows=[]
 skipped_helpers=[]
 skinned=key.startswith('Fish_') or key=='Ambient_Jellyfish_A'
 for o in imported:
  if o.type!='MESH':continue
  # Blender glTF importer creates Icosphere custom bone helper geometry
  # that is NOT authored in the GLB. Never copy this into world previews.
  # The real ordinary fish has exactly one skinned mesh with Armature modifier.
  if skinned and not any(m.type=='ARMATURE' for m in o.modifiers):
   skipped_helpers.append(o.name)
   continue
  # Static evaluated snapshot only for actual preview (rig/source untouched).
  if any(m.type=='ARMATURE' for m in o.modifiers):
   mesh=bpy.data.meshes.new_from_object(o.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
  else:mesh=o.data.copy()
  if skinned:
   assert list(mesh.materials)==list(o.data.materials) and len(mesh.uv_layers)==len(o.data.uv_layers),f'{key} snapshot lost original UV/material'
  rows.append((mesh,o.matrix_world.copy(),o.name))
 for o in imported:bpy.data.objects.remove(o,do_unlink=True)
 if skinned:
  assert len(rows)==1 and all('Icosphere' not in x[2] for x in rows),f'{key} unexpected mesh scope'
 cache[k]=rows
 loads[k]={'Path':str(p.relative_to(WORK)),'SHA256':hashlib.sha256(p.read_bytes()).hexdigest(),'Parts':len(rows),'SkippedRigDisplayMeshHelpers':skipped_helpers}
 return rows
def instantiate(key,name,pos,yaw,scale,col,kind,lod=False):
 rows=get_parts(key,lod)
 if not rows:return False
 # Roblox Y yaw becomes Blender Z yaw; actual pivot ground origin.
 trans=Matrix.Translation(B(*pos))@Matrix.Rotation(math.radians(yaw),4,'Z')@Matrix.Scale(scale,4)
 for mesh,matrix,n in rows:
  o=bpy.data.objects.new(f'{name}__{n}',mesh);col.objects.link(o);o.matrix_world=trans@matrix;o['ActualSourceTemplate']=key;o['PlacementKind']=kind
 placements.append({'Id':name,'Template':key,'Lod':1 if lod else 0,'PositionRoblox':list(pos),'Yaw':yaw,'Scale':scale,'Kind':kind})
 return True
# Actual canonical only. Root review screenshot contains only frozen key set
# for flora, plus already exported structural context; full pass after owners freeze.
for s in W['HabitatSites']:
 x,y,z=coord(s['Position'])
 if ROOT_ONLY and (z<40 or x<75 or x>370 or z>410):continue
 # Preserve real site name, position, scale and yaw. Native collider remains
 # existing WorldBuilder; these imported objects are offline scene proof.
 lod=not ROOT_ONLY and (x<0 or z>430)
 if key:=s.get('Template'):
  instantiate(key,s['Id'],(x,y,z),s['Yaw'],s['Scale'],C,'CanonicalExistingSite',lod and file_for(key,True) is not None)
if not ROOT_ONLY:
 g=W['Gate'];instantiate('SaltglassGateArch','SaltglassGate',(g['Center']['X'],g['ArtFloorY'],g['Center']['Z']),0,g['ArtScale'],C,'CanonicalGate')
 instantiate('Distant_Leviathan_Fossil_A','OptionalExteriorFossil',(-460,-125,460),-45,2,C,'ExteriorVisualOnlyCandidate',True)
 # Optional approved decoration candidate: use only actual certified
 # source sites with exact t=0 drift position/yaw, rig rest preview; respect static
 # desktop near budget. Never add an encounter/collectible or new spawn.
 if '--ambient-confirmed' in argv:
  src=WORK.parent/'ocean_v12_ocean_ambient_candidate'/'src'/'overhaul_world'/'OceanDecorativePresentation.luau'
  raw=src.read_text()
  candidates=[]
  for name,x,y,z,phase in re.findall(r'Id="(JellyReef[^"]+)",ZoneId="SaltglassReach",Position=v\(([-.\d]+),([-.\d]+),([-.\d]+)\),Phase=([-.\d]+)',raw):
   x,y,z,phase=map(float,(x,y,z,phase))
   pos=(x+2.2*math.sin(phase),y+.65*math.sin(phase)+.3*math.cos(phase),z+1.8*math.cos(phase))
   candidates.append((math.hypot(x-246,z+283),name,pos,math.degrees(phase+.16*math.sin(phase))))
  assert len(candidates)==6,'Actual optional marine source sites changed'
  for _,name,pos,yaw in sorted(candidates)[:4]:
   assert instantiate('Ambient_Jellyfish_A',name,pos,yaw,1,D,'CertifiedAmbientDecorationCandidatePose',False)
 # Actual current revised, independently validated fleet geometry, at
 # source-certified level hull preview positions. Only explicit preview use.
 if '--carrier-approved' in argv:
  assert instantiate('MANTA_02','MANTA_Saltwater_Preview',(272,-35,-269),34,1,F,'ActualCurrentCarrierScalePreview')
  assert instantiate('GUPPY_01','GUPPY_Freshwater_Preview',(-5,-13,168),-104,1,F,'ActualCurrentCarrierScalePreview')
 # Two explicit proposed nearby visual-only accents at actual flat reef
 # floor, outside the route clearance and canonical fish slots.
 instantiate('Habitat_ReefGarden_A','Salt_CuratedReefAccent_A',(245,-47.96,-242),32,.76,D,'ProposedVisualOnlyFloorAccent')
 instantiate('Habitat_ReefGarden_B','Salt_CuratedReefAccent_B',(297,-47.96,-263),-18,.76,D,'ProposedVisualOnlyFloorAccent')
# Actual final architectural art composition, chosen from direct source
# footprint/reserve validation and prior actual Blender player sightlines.
# No implied runtime interaction, collision admission, spawn or reward.
if '--architecture-confirmed' in argv:
 scenic=json.loads((P/'scenic_composition_final.json').read_text())
 for place in scenic['Placements']:
  key=place['Template'];asset=scenic['AssetMetadata'][key];p=WORK/asset['Path']
  assert p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest()==asset['SHA256'],f'Current actual source changed: {key}'
  assert file_for(key)==p
  assert instantiate(key,place['Id'],place['Position'],place['YawDeg'],place['Scale'],D,'ProposedScenicCourt_'+place['Role'])
# Actual existing Pebblefin verified static rest mesh on true authored slots.
# Do not synthesize any fish position, identity or hidden gameplay state.
if not ROOT_ONLY and '--no-fish-pending' not in argv:
 frozen={'Pebblefin','Dartfin','Bristleback'}
 if '--all-fish-confirmed' in argv:frozen.update({'Needlefin','Glowgill','Anchorjaw'})
 for s in W['SpawnSites']:
  if s['SpeciesId'] not in frozen:continue
  instantiate('Fish_'+s['SpeciesId']+'_A',s['Id'],coord(s['Position']),30,1,F,'CanonicalSpawnScalePreview',False)
# Real geometry raycasts on actual proposed rock meshes, exact selected flora
# placement on terracing. These are art-only decorative placement proposals,
# not new authored gameplay sites. Limit to near-landmark accents, no fake reef.
rand=random.Random(718224);rootCrystals=0;caps={'SunlitShelf':0,'Rootmaze':0,'DeepGrotto':0,'SaltglassReach':0}
hero={'SunlitShelf':(169,170),'Rootmaze':(216,264),'DeepGrotto':(-165,437),'SaltglassReach':(265,-250)}
def priority(q):
 a=hero[q['Zone']];x,_,z=q['Position'];return math.hypot(x-a[0],z-a[1])
for q in sorted(PLAN['Formations'],key=priority):
 if q['Kind']!='ProposedInterior':continue
 x,y,z=q['Position'];zone=q['Zone'];r=q['ClearanceRadius']
 if ROOT_ONLY and (zone not in ('SunlitShelf','Rootmaze') or x<130 or x>320 or z<120 or z>360):continue
 if caps[zone]>= (10 if ROOT_ONLY else 30):continue
 rock=bpy.data.objects.get(q['Name'])
 if rock is None:continue
 keys={'SunlitShelf':['Habitat_ShelfGarden_A','Habitat_FreshReeds_A'],'Rootmaze':['Habitat_RootBed_A','Habitat_RootBed_A'],'DeepGrotto':['Habitat_GrottoGarden_A','Habitat_GrottoGlow_A'],'SaltglassReach':['Habitat_ReefGarden_A','Habitat_ReefGarden_B']}[zone]
 inv=rock.matrix_world.inverted()
 used=[]
 for j in range(2):
  key=keys[j]
  mineral=zone=='Rootmaze' and 130<x<310 and 170<z<330 and rootCrystals<3 and j==1 and not ROOT_ONLY
  if mineral:key='Habitat_GrottoGlow_A'
  if file_for(key) is None:continue
  dims=meta.get(key,{}).get('BoundsRobloxYUp',[[-4,-.2,-4],[4,5,4]])[1]
  scale=.50 if mineral else (.87 if j==0 else .67)
  for attempt in range(32):
   angle=rand.uniform(0,math.tau);dist=r*rand.uniform(.46,.91);wx=x+math.cos(angle)*dist;wz=z+math.sin(angle)*dist
   if any(math.hypot(wx-a,wz-b)<6 for a,b in used):continue
   hit,loc,normal,_=rock.ray_cast(inv@B(wx,0,wz),Vector((0,0,-1)),distance=200)
   if not hit or normal.z<.50:continue
   point=rock.matrix_world@loc
   # No vegetation or decoration shall extend into the preserved shallow
   # hull cruise lane. Actual rock terrace landing, not floating placement.
   if point.z+float(dims[1])*scale>-16.7:continue
   if point.z-y<.5 or point.z-y>max(3,min(14,q['Height']*.66)):continue
   pos=(float(point.x),float(point.z+.06),float(-point.y))
   if instantiate(key,q['Name']+f'_ArtAccent{j+1}',pos,math.degrees(angle),scale,D,'ProposedVisualRockTerraceAccent'):
    used.append((wx,wz));caps[zone]+=1
    if mineral:rootCrystals+=1
   break
# Source actual immersive cameras with unobstructed low view.
preview=bpy.data.collections.get('98_Preview_Only')
def cam(name,pos,target,lens=25):
 d=bpy.data.cameras.new(name);o=bpy.data.objects.new(name,d);preview.objects.link(o);o.location=B(*pos);o.rotation_euler=(B(*target)-o.location).to_track_quat('-Z','Y').to_euler();d.lens=lens;d.clip_start=.15;d.clip_end=1600;return o
def light(name,pos,target,energy,color,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);preview.objects.link(o);o.location=B(*pos);o.rotation_euler=(B(*target)-o.location).to_track_quat('-Z','Y').to_euler();return o
views={
 'Rootmaze_Canyon':((232,-43,249),(192,-44,284),24) if '--architecture-confirmed' not in argv else ((240,-43,263),(202,-45,308),24),
 'SunlitShelf_Approach':((163,-19,116),(177,-21,158),24) if '--architecture-confirmed' not in argv else ((9,-16,148),(-25,-21,194),25),
 'DeepGrotto_Expedition':((-178,-119,390),(-162,-113,451),23) if '--architecture-confirmed' not in argv else ((-176,-114,390),(-183,-118,425),24),
 'Saltglass_Reach':((220,-39,-256),(233,-37,-298),24) if '--architecture-confirmed' not in argv else ((204,-36,-224),(246,-39,-270),24),
 'DeepGrotto_ScenicCourt':((296,-111,431),(247,-117,489),24),
 'Ocean_Geometry_Overview':((0,950,95),(0,-47,95),34),
}
# Actual primary light plus depth-based atmospheric compositor produces a
# clear true render without unavailable hardware denoising; no false particles.
scene.render.engine='CYCLES';scene.cycles.use_denoising=False;scene.cycles.samples=48;scene.cycles.adaptive_threshold=.018
scene.cycles.max_bounces=4;scene.cycles.diffuse_bounces=2;scene.cycles.glossy_bounces=1;scene.cycles.transmission_bounces=2
scene.render.resolution_x=1152;scene.render.resolution_y=648;scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.86
for ob in bpy.data.objects:
 if ob.name.startswith('RENDER_ONLY_UnderwaterVolume'):ob.hide_render=True
scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.025,.16,.42,1)
scene.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.88
scene.world.mist_settings.start=12;scene.world.mist_settings.depth=175;scene.world.mist_settings.falloff='QUADRATIC'
if scene.use_nodes:
 nt=scene.node_tree;mix=next(v for v in nt.nodes if v.bl_idname=='CompositorNodeMixRGB');mix.inputs[2].default_value=(.016,.19,.50,1)
 rl=next(v for v in nt.nodes if v.bl_idname=='CompositorNodeRLayers');mul=nt.nodes.new('CompositorNodeMath');mul.operation='MULTIPLY';mul.inputs[1].default_value=.76;nt.links.new(rl.outputs['Mist'],mul.inputs[0]);nt.links.new(mul.outputs[0],mix.inputs[0])
 bilateral=nt.nodes.new('CompositorNodeBilateralblur');bilateral.iterations=3;bilateral.sigma_color=.085;bilateral.sigma_space=2.0
 nt.links.new(mix.outputs[0],bilateral.inputs[0]);nt.links.new(mix.outputs[0],bilateral.inputs[1]);comp=next(v for v in nt.nodes if v.bl_idname=='CompositorNodeComposite');glare=nt.nodes.new('CompositorNodeGlare');glare.glare_type='FOG_GLOW';glare.quality='HIGH';glare.threshold=1.5;glare.size=7
 nt.links.new(bilateral.outputs[0],glare.inputs[0]);nt.links.new(glare.outputs[0],comp.inputs[0])
for n in views:
 p,t,l=views[n];o=cam(n,p,t,l)
 if n=='Ocean_Geometry_Overview':o.data.type='ORTHO';o.data.ortho_scale=1410
# exact imported scope from actual templates, independent of parent source.
(OUT/'exports'/('EarlyRoot_CanonicalAssembly.json' if ROOT_ONLY else 'Integrated_CanonicalAssembly.json')).write_text(json.dumps({'LoadedTemplates':loads,'Placements':placements,'DecorativeAccents':caps,'RootmazeMineralAccentCount':rootCrystals,'Kind':'Actual Blender art preview, not Studio or published runtime'},indent=2))
print('ASSEMBLY',len(loads),'actual templates',len(placements),'instances','accent counts',caps,flush=True)
if SAVE:bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'exports'/('EarlyRoot_ArtPreview.blend' if ROOT_ONLY else 'Integrated_OceanArtPreview.blend')))
render_list=['Rootmaze_Canyon'] if ROOT_ONLY else ['Saltglass_Reach','SunlitShelf_Approach','Rootmaze_Canyon','DeepGrotto_Expedition','Ocean_Geometry_Overview']
if '--sunlit-only' in argv:render_list=['SunlitShelf_Approach']
if '--overview-only' in argv:render_list=['Ocean_Geometry_Overview']
if '--root-scene-only' in argv:render_list=['Rootmaze_Canyon']
if '--salt-only' in argv:render_list=['Saltglass_Reach']
if '--deep-only' in argv:render_list=['DeepGrotto_Expedition']
if '--habitats-only' in argv:render_list=['Saltglass_Reach','SunlitShelf_Approach','Rootmaze_Canyon','DeepGrotto_Expedition','DeepGrotto_ScenicCourt']
if '--assembly-only' in argv:render_list=[]
if '--reef-and-root' in argv:render_list=['Saltglass_Reach','Rootmaze_Canyon']
for n in render_list:
 scene.camera=bpy.data.objects[n]
 p,t,_=views[n];fill=None
 # Clear filtered daylight in shallow habitats; blue distance, neutral/warm
 # local illumination, dark deep rock. These are preview-only lights.
 sun=bpy.data.objects.get('Filtered blue overhead')
 light_palette={'SunlitShelf_Approach':(2.8,(1.0,.96,.78)),'Rootmaze_Canyon':(2.8,(.82,.92,1.0)),'Saltglass_Reach':(3.0,(1.0,.96,.84)),'DeepGrotto_Expedition':(1.7,(.42,.68,1.0)),'DeepGrotto_ScenicCourt':(1.7,(.42,.68,1.0)),'Ocean_Geometry_Overview':(3.1,(1.0,.95,.83))}
 if sun:
  sun.data.energy,sun.data.color=light_palette[n]
 if n!='Ocean_Geometry_Overview':
  fill=light('RENDER_Only_LocalSoftSurface', (p[0]-18,p[1]+32,p[2]-15),t,34000,((1.0,.98,.88) if n in ('SunlitShelf_Approach','Saltglass_Reach') else (.79,.89,1.0)),54)
 if n=='Ocean_Geometry_Overview':
  # Isolate actual geology layout, no atmospheric distance haze at bird's eye.
  scene.world.mist_settings.start=150;scene.world.mist_settings.depth=1800;scene.render.resolution_x=1100;scene.render.resolution_y=1000
 else:
  scene.world.mist_settings.start=12;scene.world.mist_settings.depth=175;scene.render.resolution_x=1152;scene.render.resolution_y=648
  colors={'Rootmaze_Canyon':(.026,.13,.28,1),'Saltglass_Reach':(.036,.22,.39,1),'SunlitShelf_Approach':(.07,.26,.36,1),'DeepGrotto_Expedition':(.012,.07,.19,1),'DeepGrotto_ScenicCourt':(.012,.07,.19,1)}
  if scene.use_nodes:mix.inputs[2].default_value=colors[n]
 scene.render.filepath=str(OUT/'preview'/('Early_'+n+'.png' if ROOT_ONLY else 'Integrated_'+n+'.png'))
 bpy.ops.render.render(write_still=True)
 print('RENDER DONE',n,flush=True)
 if fill:bpy.data.objects.remove(fill,do_unlink=True)
