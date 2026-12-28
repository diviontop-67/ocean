"""Render exact complete individual paid-piece Blender master. One final
colored architectural cutaway; optional paid decor and illustrative approved
specimens separate, never permanent grants. Partial views show only exact
already-required paid groups, no fake Studio screenshot."""
import bpy,sys,json,math,hashlib,struct,subprocess
from pathlib import Path
from mathutils import Vector
R=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
stage=sys.argv[sys.argv.index('--')+1]if '--'in sys.argv else'Section'
L=json.loads((R/'reports/ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json').read_text());master=R/L['ExactMasterBlendRelative'];assert sha(master)==L['ExactMasterBlendSHA256'];bpy.ops.wm.open_mainfile(filepath=str(master));sc=bpy.context.scene
schoolproof=None
if stage=='Section'and 'multiple-fish-preview' in sys.argv:
 sys.path.insert(0,str(R/'source'))
 from add_preview_school_examples import add_extra_examples
 schoolproof=add_extra_examples(sc,R.parent,L)
 (R/'reports/ACTUAL_CONDITIONAL_MULTIPLE_FISH_PREVIEW_PROOF.json').write_text(json.dumps(schoolproof,indent=2)+'\n')
allgroups={o.get('PieceId'):o for o in sc.objects if 'PieceId'in o};assert set(allgroups)==set(L['PaidRows'])and len(allgroups)==884
paid=set(allgroups)if stage=='Section'else set(L['PrivateCorePaidIds']if stage=='PrivateCore'else L['PublicStarterCorePaidIds'])
visible=[];hidden=[];paid_lights=[]
def hide_tree(g,hide):
 g.hide_render=hide
 for o in g.children_recursive:o.hide_render=hide
for pid,g in allgroups.items():
 rr=L['PaidRows'][pid];show=pid in paid
 if show and rr.get('IsActualCeilingFixture'):paid_lights.append(pid) # light representation only for purchased existing fixture
 if stage=='Section':
  bb=rr['ActualImportedPlotBoundsXYZ'];cat=rr['Category']
  if rr['SourceFamily']=='Architecture' and (cat in ('RoofCladdingSection','OverheadFrameSection')or bb[0][2]<-33.70 or bb[1][0]>33.70):show=False
  if rr.get('IsActualCeilingFixture') or pid.startswith('Service:OwnerBadge'):show=False
 hide_tree(g,not show)
 (visible if show else hidden).append(pid)
optional=[]
for o in sc.objects:
 if 'OptionalSocketId'in o:
  show=stage=='Section';hide_tree(o,not show)
  if show:optional.append(o['OptionalSocketId'])
# Optional illustrative actual fish source groups, if root explicitly
# approved separately, are visible only in the fully completed example.
specimens=[]
for o in sc.objects:
 if 'ConditionalSpecimenExampleId'in o:
  show=stage=='Section';hide_tree(o,not show)
  if show:specimens.append(o['ConditionalSpecimenExampleId'])
# Ground/apron is only inspection context, not an unpaid permanent floor.
def material(n,c):
 m=bpy.data.materials.new(n);m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=.78;return m
def cube(n,p,dim,m):
 bpy.ops.mesh.primitive_cube_add(size=1,location=p);o=bpy.context.object;o.name=n;o.dimensions=dim;o.data.materials.append(m);return o
pad=cube('PreviewOnly_ExactPlotDatum',(0,0,-.35),(72,82,.26),material('PreviewOnlyNeutralPlotBase',(.28,.33,.31)))
ground=cube('PreviewOnly_InfiniteStudio',(0,0,-.64),(2400,2400,.24),material('PreviewOnlyDarkMarineStudio',(.052,.11,.14)))
sc.render.engine='CYCLES';sc.cycles.samples=18 if stage=='Section'else 12;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.11;sc.cycles.use_denoising=False
sc.cycles.max_bounces=7;sc.cycles.diffuse_bounces=2;sc.cycles.glossy_bounces=2;sc.cycles.transmission_bounces=3;sc.cycles.transparent_max_bounces=20
sc.render.resolution_x=1150 if stage=='Section'else 850;sc.render.resolution_y=860 if stage=='Section'else 640;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG'
sc.world=bpy.data.worlds.new('PaidGalleryPreviewDaylight');sc.world.use_nodes=True;sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.25,.35,.43,1);sc.world.node_tree.nodes['Background'].inputs[1].default_value=.46
sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=-.35
def area(n,p,c,energy,size,target,specular=.16):
 d=bpy.data.lights.new(n,'AREA');d.energy=energy;d.color=c;d.shape='DISK';d.size=size;d.specular_factor=specular;o=bpy.data.objects.new(n,d);sc.collection.objects.link(o);o.location=p;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('PreviewOnlyEnvironmentalDaylight',(-26,38,82),(1,.94,.82),44000,53,(0,0,0))
area('PreviewOnlyMarineSkyfill',(47,24,60),(.72,.88,1),33000,53,(0,0,0))
area('PreviewOnlySoftRim',(2,-55,57),(.76,.92,1),34000,46,(0,0,0))
# Only actual already bought fixture IDs receive source preview illumination
# at their real exact positions. Cutaway removes ceiling geometry to show
# galleries, not those fixtures' light in the complete example. No native
# PointLight, free permanent component or light entitlement is generated.
for pid in paid_lights:
 rr=L['PaidRows'][pid];x,y,z=rr['PlotOriginXYZ'];loc=(x,-z,y-.65)
 area('PreviewIlluminationFromPaid_'+pid,loc,(.91,.96,1),680+43*max(0,y-10),2.2,(x,-z,0),0.0)
d=bpy.data.cameras.new('ActualGalleryCutawayCamera');cam=bpy.data.objects.new('ActualGalleryCutawayCamera',d);sc.collection.objects.link(cam);sc.camera=cam;d.type='ORTHO';d.clip_end=5000
if stage=='Section':pos=(24,75,190);target=(0,0,4)
elif stage=='PrivateCore':pos=(22,53,52);target=(0,20,1)
else:pos=(38,65,56);target=(0,18,5)
cam.location=pos;t=Vector(target);q=(t-cam.location).to_track_quat('-Z','Y');cam.rotation_euler=q.to_euler();sc.view_layers[0].update()
# True geometry-framing, no crop/caption over paid features. Full actual
# cutaway includes entire exact plot; compact stages frame just actual paid
# pieces and leave neutral context outside the private route.
pts=[]
for pid in visible:
 for o in allgroups[pid].children_recursive:
  if o.type=='MESH' and not o.hide_render:pts.extend(o.matrix_world@v.co for v in o.data.vertices)
if stage=='Section':
 pts.extend(pad.matrix_world@v.co for v in pad.data.vertices)
 for o in sc.objects:
  if o.type=='MESH'and not o.hide_render and (o.get('ParentOptionalSocketId')or o.get('ParentConditionalSpecimenId')):
   pts.extend(o.matrix_world@v.co for v in o.data.vertices)
right=q@Vector((1,0,0));up=q@Vector((0,1,0));xx=[(v-t).dot(right)for v in pts];yy=[(v-t).dot(up)for v in pts];cam.location+=right*(min(xx)+max(xx))*.5+up*(min(yy)+max(yy))*.5
d.ortho_scale=1.14*max(max(xx)-min(xx),(max(yy)-min(yy))*sc.render.resolution_x/sc.render.resolution_y)
if stage!='Section':d.ortho_scale=max(d.ortho_scale,19 if stage=='PrivateCore'else 32)
out=R/'previews'/('Unified884_Actual_'+stage+'.png');rawout=R/'previews'/('Unified884_Actual_'+stage+'_Raw.png');sc.render.filepath=str(rawout);bpy.ops.render.render(write_still=True)
def sanitize_png(path):
 # Preserve the exact IDAT compressed image bytes, plus visual color profile
 # and essential PNG chunks. Drop ancillary metadata (text, EXIF, timestamp).
 b=path.read_bytes();assert b[:8]==b'\x89PNG\r\n\x1a\n';p=8;parts=[b[:8]];idat=[];removed=[]
 keep={b'IHDR',b'PLTE',b'IDAT',b'IEND',b'gAMA',b'cHRM',b'sRGB',b'iCCP',b'sBIT',b'tRNS',b'pHYs'}
 while p<len(b):
  n,t=struct.unpack_from('>I4s',b,p);e=p+12+n;assert e<=len(b)
  if t in keep:parts.append(b[p:e])
  else:assert t[0]&32;removed.append(t.decode('ascii'))
  if t==b'IDAT':idat.append(b[p+8:p+8+n])
  p=e
 cooked=b''.join(parts);q=8;check=[]
 while q<len(cooked):
  n,t=struct.unpack_from('>I4s',cooked,q)
  if t==b'IDAT':check.append(cooked[q+8:q+8+n])
  q+=12+n
 assert idat==check and q==len(cooked)
 path.write_bytes(cooked);return {'RemovedAncillaryChunks':removed,'ExactOriginalIDATPreservedSHA256':hashlib.sha256(b''.join(idat)).hexdigest(),'ActualImagePixelsUnchangedByPNGMetadataSanitation':True}
rawmetadata=sanitize_png(rawout)
# Actual image only: deterministic, fixed planar-RGB non-local means
# noise reduction. No AI-generated fill, altered geometry, content, labels
# or resampling. OIDN was unavailable in this actual Blender 4.3 build.
filter_spec='format=gbrp,nlmeans=s=7:p=5:r=11,format=rgb24'
subprocess.run(['ffmpeg','-y','-v','error','-threads','1','-filter_threads','1','-i',str(rawout),'-vf',filter_spec,'-frames:v','1','-map_metadata','-1',str(out)],check=True)
metadata=sanitize_png(out)
assert struct.unpack_from('>II',out.read_bytes(),16)==struct.unpack_from('>II',rawout.read_bytes(),16)
proof={'Stage':stage,'ActualMasterSourceSHA256':sha(master),'ExactCompletePaidMasterRootCount':884,'ActualPaidPreviewStateCount':len(paid),'ActualVisiblePurchasedPieceIds':visible,'ActuallyHiddenForCutawayOrUnpurchasedIds':hidden,'ActualOptionalPaidExamplesShown':optional,'ActualConditionalSpecimenExamplesShown':specimens,'ConditionalMultipleFishPreviewProof':schoolproof,'ActualPaidFixturePositionPreviewIlluminationIds':paid_lights,'NoFreeDecorationOrFixtureEntitlement':True,'PreviewContextOnlyNotNative':True,'ActualSourceRenderRelative':str(out.relative_to(R)),'ActualSourceRenderSHA256':sha(out),'NativePNGMetadataSanitation':metadata,'ActualUnfilteredCorrectedRenderRelative':str(rawout.relative_to(R)),'ActualUnfilteredCorrectedRenderSHA256':sha(rawout),'ActualUnfilteredPNGMetadataSanitation':rawmetadata,'PreviewOnlyColorAndDenoiseCorrection':{'Denoised':True,'NonGenerativeDenoiseFilter':filter_spec,'NativeOIDNUnavailable':True,'Exposure':-.35,'ActualPaidFixtureSpecularFactor':0.0,'EnvironmentalSpecularFactor':.16,'NoSourceModelMaterialsGeometryOrFixturePositionsChanged':True},'ActualCameraPlotTransformBlender':[float(a)for row in cam.matrix_world for a in row],'ActualOrthoScale':d.ortho_scale}
(R/'reports'/('ACTUAL_884_PREVIEW_'+stage+'_PROOF.json')).write_text(json.dumps(proof,indent=2)+'\n')
print('ACTUAL PAID SOURCE PREVIEW',stage,len(paid),len(visible),len(optional),len(paid_lights),sha(out),flush=True)
