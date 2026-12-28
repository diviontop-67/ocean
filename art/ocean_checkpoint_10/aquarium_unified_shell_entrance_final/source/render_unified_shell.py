"""Actual authored shell preview; context plane is a preview scene only.
Only finished actual tanks/floor asset files are imported; missing gallery
contents remain absent, not speculative models. Section hides actual source
objects solely as an architectural cutaway view, never changes art files."""
import bpy,sys,json,math,hashlib
from pathlib import Path
from mathutils import Vector,Matrix
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
mode=sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else ['Exterior']
src=ROOT/'delivery/UnifiedModernAquariumShell.blend'
bpy.ops.wm.open_mainfile(filepath=str(src));sc=bpy.context.scene
ASSETROOT=ROOT.parent
manifest=json.loads((ROOT/'reports/UNIFIED_SHELL_Near_ACTUAL_MODEL_LEDGER.json').read_text());exact={o.get('PieceId'):o for o in sc.objects if 'PieceId'in o};assert set(exact)==set(OWN)
stage=mode[0]
# Actual scene instancing from verified local raw paths. No fake published IDs.
proof={'ShellSourceSHA256':sha(src),'Stage':stage,'ActualVisibleShellPieces':[],'ActualContextArt':[],'NativeStudioScreenshot':False,'PreviewOnlyCutaway':stage=='Section'}
def addraw(p,expected,origin,yaw=0,label=''):
 assert sha(p)==expected,(p,'wrong exact raw bytes')
 before=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(p));objs=set(sc.objects)-before
 roots=[o for o in objs if o.parent not in objs]
 T=Matrix.Translation((origin[0],-origin[2],origin[1]))@Matrix.Rotation(math.radians(yaw),4,'Z')
 for o in roots:o.matrix_world=T@o.matrix_world
 for o in objs:o['PreviewContext']=label
 proof['ActualContextArt'].append({'label':label,'RawSHA256':expected,'PlotOrigin':origin,'Yaw':yaw})
 return objs
paid=set(P)
if stage in ('PrivateCore','PublicCore'):
 paid=set(C['StarterCoreRequired' if stage=='PrivateCore' else 'StarterPublicCoreRequired'])
 if stage=='PublicCore':
  # Actual support addition, recursively include existing legitimate
  # header/post/foundation prerequisites (one branch deterministically).
  todo=list(paid)
  while todo:
   k=todo.pop();r=P[k];deps=list(r['RequiresAll'])
   if k in manifest['ProposedMeasuredSupportDependencies']:deps+=manifest['ProposedMeasuredSupportDependencies'][k]['AddRequiresAll']
   for g in r['RequiresAnyGroups']:
    if not paid.intersection(g):deps.append(g[0])
   for d in deps:
    if d not in paid:paid.add(d);todo.append(d)
# All160 actual paid floor placements and the separate 47 verified light,
# service and identity piece placements. Only actual selected paid rows
# rendered in partial views; section omits ceiling fixtures with cut roof.
fbase=ASSETROOT/'aquarium_unified_interior';fm=json.loads((fbase/'reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json').read_text())
for r in fm['Pieces']:
 if r['PieceId']not in paid:continue
 k=r['NearAssetKey'];rr=fm['RawMeshes'][k];p=fbase/rr['Path'];assert rr['SHA256']==r['NearSHA256']
 addraw(p,rr['SHA256'],r['PlacementPlotLocalXYZ'],r['YawDegrees'],r['PieceId'])
fx=json.loads((fbase/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json').read_text());actual_paid_preview_lights=[]
for r in fx['Pieces']:
 if r['PieceId']not in paid or (stage=='Section' and (r['Category']=='IndividualCeilingLight' or r['PieceId'].startswith('Service:OwnerBadge'))):continue
 k=r['NearAssetKey'];rr=fx['RawMeshes'][k];p=fbase/rr['RelativeFile'];assert rr['SHA256']==r['NearSHA256']
 # The four independent counters may be rebaked during architecture-only
 # front review; never use a current hash-mismatching raw asset.
 if sha(p)!=rr['SHA256'] and stage in ('Approach','Exterior') and r['PieceId'] in ('Service:BuildCounterBase','Service:BuildDisplay','Service:ReceptionBase','Service:ReceptionCounterTop'):continue
 addraw(p,rr['SHA256'],r['PlacementPlotLocalXYZ'],r['YawDegrees'],r['PieceId'])
 if r['Category']=='IndividualCeilingLight':actual_paid_preview_lights.append(r)
tbase=ASSETROOT/'aquarium_exhibits_modern/starter_a_clear_revision';tm=json.loads((tbase/'STARTERA_ARTIST_MANIFEST.json').read_text())
if stage in ('PrivateCore','PublicCore'):
 for pid,r in tm['Near']['Pieces'].items():
  if pid in paid:addraw(tbase/r['File'],r['SHA256'],tm['TankOriginPlotXYZ'],tm['TankYaw'],pid)
else:
 a=tm['Near']['AssembledProofOnly'];addraw(tbase/a['File'],a['SHA256'],tm['TankOriginPlotXYZ'],tm['TankYaw'],'Actual finished Starter A assembly proof')
 # New real distinctly curved completed models (not speculative tank
 # placeholders). Prefer freshly verified individual paid elevated Apex
 # assembly; fall back only to explicitly historical actual prior art.
 seen_tanks=set()
 # Root's current exterior/arrival review is architecture-only. Omit
 # currently rejected/in-progress gallery artwork rather than claim an
 # approved complete interior. Actual final section after all ten are
 # visually accepted can read the exact complete verified source set.
 accepted=['TankStarterB','TankStarterC','TankApexA'] if stage in ('Exterior','Approach') else ['TankStarterB','TankReefA','TankStarterC','TankReefB','TankBrineA','TankBrineB','TankRiverA','TankDeepA','TankApexA']
 for tid in accepted:
  mroot=ASSETROOT/'aquarium_exhibits_modern/modular_remaining';d=mroot/'models'/tid
  mp=d/(tid+'_ARTIST_MANIFEST.json');vp=d/(tid+'_FRESH_REIMPORT_GEOMETRY_PROOF.json')
  # Import only actual fully verified exact current immutable version.
  # In-progress regenerated meshes fail closed without invented replacements.
  if not(mp.exists() and vp.exists()):continue
  m=json.loads(mp.read_text());v=json.loads(vp.read_text())
  if v['ManifestSHA256']!=sha(mp):continue
  a=m['Near']['AssembledProofOnly'];p=mroot/a['File']
  if not p.exists() or sha(p)!=a['SHA256']:continue
  addraw(p,a['SHA256'],m['TankOriginPlotXYZ'],m['TankYaw'],'Actual '+tid+' assembled context');seen_tanks.add(tid)
 if 'TankApexA' not in seen_tanks:
  p=ASSETROOT/'aquarium_exhibits_modern/models/AquariumTank_Apex/AquariumTank_Apex.glb';addraw(p,J['RawApexSourceSHA256'],[0,.12,13],0,'Historical actual elevated Apex art (modular successor pending exact proof)')
for pid,o in exact.items():
 row=OWN[pid];bounds=manifest['Rows'][pid]['ActualPlotBoundsXYZ'];show=pid in paid
 if stage=='Section':
  # Remove actual roof and front external wall section, and camera-facing
  # external side for architectural cutaway. All internal actual gallery
  # dividers remain visible, so the door sequence/footprint stays truthful.
  if row['Category'] in ('RoofCladdingSection','OverheadFrameSection'):show=False
  if bounds[0][2]<-33.7 or bounds[1][0]>33.7:show=False
 o.hide_render=not show
 if show:proof['ActualVisibleShellPieces'].append(pid)
# Simple neutral presentation pad, not permanent purchasable floor art.
def material(n,c):
 m=bpy.data.materials.new(n);m.use_nodes=True;m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*c,1);m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.77;return m
def cube(n,loc,scale,m):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=n;o.dimensions=scale;o.data.materials.append(m);return o
cube('Preview context only - exact 72x82 plot pad',(0,0,-.34),(72,82,.26),material('PreviewContextNeutralPlot',(.34,.37,.35)))
cube('Preview context only - surrounding neutral ground',(0,0,-.62),(2400,2400,.25),material('PreviewBackdropDeepCoast',(.075,.14,.17)))
sc.render.engine='CYCLES';sc.cycles.samples=26;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.075;sc.cycles.use_denoising=False;sc.cycles.diffuse_bounces=3;sc.cycles.glossy_bounces=3;sc.cycles.transparent_max_bounces=8
sc.render.resolution_x=1100;sc.render.resolution_y=830;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG'
sc.world=bpy.data.worlds.new('MuseumDaylightPreview');sc.world.use_nodes=True;sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.30,.45,.56,1);sc.world.node_tree.nodes['Background'].inputs[1].default_value=.55
sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.05
def area(n,p,c,energy,size):
 d=bpy.data.lights.new(n,'AREA');d.energy=energy;d.color=c;d.shape='DISK';d.size=size;o=bpy.data.objects.new(n,d);sc.collection.objects.link(o);o.location=p;o.rotation_euler=(-Vector(p)).to_track_quat('-Z','Y').to_euler()
# Big soft gallery daylight, no permanent free interior light fixture.
area('Preview only sun',(-27,42,72),(1,.94,.83),80000,55)
area('Preview only skyfill',(43,36,43),(.69,.86,1),45000,60)
area('Preview only rim',(12,-48,42),(.78,.91,1),70000,46)
# Source render lighting representation of already paid visible fixtures,
# no permanent extra meshes/light entitlement, no native light activation.
# The cutaway deliberately omits roof lights. Do not invent unbought lights
# during the private/public stages.
for r in actual_paid_preview_lights:
 x,y,z=r['PlacementPlotLocalXYZ'];name='PreviewLightFromActualPaid_'+r['PieceId']
 d0=bpy.data.lights.new(name,'AREA');d0.energy=1300+90*max(0,y-10);d0.color=(.88,.96,1.0);d0.shape='DISK';d0.size=2.5
 o=bpy.data.objects.new(name,d0);sc.collection.objects.link(o);o.location=(x,-z,y-.72);o.rotation_euler=(0,0,0)
proof['IlluminationPreviewOnlyFromExactPurchasedFixtureIds']=[r['PieceId']for r in actual_paid_preview_lights]
d=bpy.data.cameras.new('ArchitectInspection');cam=bpy.data.objects.new('ArchitectInspection',d);sc.collection.objects.link(cam);sc.camera=cam;d.type='ORTHO';d.clip_end=5000
if stage=='Exterior':pos=(47,110,43);target=(0,0,9);size=108
elif stage=='Section':pos=(66,65,167);target=(0,0,4);size=104;sc.cycles.samples=22
elif stage=='Approach':
 # Camera at genuine main arrival source waypoint, body-eye height above
 # actual apron. A wide ordinary perspective shows what a player sees
 # walking into the finished front entry, not aerial proof mislabeled.
 pos=(0,40.2,4.5);target=(0,26.0,7.0);size=0;d.type='PERSP';d.lens=16.5
 sc.render.resolution_x=1000;sc.render.resolution_y=750;sc.cycles.samples=20
elif stage=='PrivateCore':
 pos=(28,55,52);target=(0,19,1.5);size=45
 sc.render.resolution_x=920;sc.render.resolution_y=690;sc.cycles.samples=18
else:
 pos=(42,58,45);target=(0,17,4);size=56
 sc.render.resolution_x=920;sc.render.resolution_y=690;sc.cycles.samples=18
cam.location=pos;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
if d.type=='ORTHO':
 d.ortho_scale=size
 if stage in ('Exterior','Section'):
  bpy.context.view_layer.update();q=cam.rotation_euler.to_quaternion();right=q@Vector((1,0,0));up=q@Vector((0,1,0));t=Vector(target)
  pts=[]
  for o in sc.objects:
   if o.type!='MESH' or o.hide_render or o.name.startswith('Preview context only - surrounding'):continue
   if 'PieceId'in o or 'PreviewContext'in o or o.name.startswith('Preview context only - exact'):
    pts.extend(o.matrix_world@v.co for v in o.data.vertices)
  xx=[(v-t).dot(right)for v in pts];yy=[(v-t).dot(up)for v in pts]
  cam.location+=right*(max(xx)+min(xx))*.5+up*(max(yy)+min(yy))*.5
  d.ortho_scale=1.12*max(max(xx)-min(xx),(max(yy)-min(yy))*sc.render.resolution_x/sc.render.resolution_y)
sc.render.filepath=str(ROOT/'previews'/('UnifiedAquarium_'+stage+'_Actual.png'));bpy.ops.render.render(write_still=True)
proof['RenderedPNGRelative']=str(Path(sc.render.filepath).relative_to(ROOT));proof['RenderedPNGSHA256']=sha(sc.render.filepath);proof['ContextPadIsNotPaidArt']=True
(ROOT/'reports'/('ActualPreview_'+stage+'.json')).write_text(json.dumps(proof,indent=2)+'\n')
