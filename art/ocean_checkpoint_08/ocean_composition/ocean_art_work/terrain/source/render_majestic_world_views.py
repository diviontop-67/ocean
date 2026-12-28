"""Render actual larger ocean source art with exact source actor/view proof,
real retained ambient lifecycle, actual near GLB floor and props, original
source optics clipped to actual geometry. Never native gameplay."""
import bpy,math,json,hashlib,sys
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent;args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
# True deterministic exact frozen assembled world; reuse in memory only.
assert '--assemble-only' in args
ns={'__file__':str(P/'assemble_majestic_scene_and_rank.py')};exec((P/'assemble_majestic_scene_and_rank.py').read_text(),ns)
S=ns['S'];B=ns['B'];sha=ns['sha'];A=ns['A'];V=json.load(open(P/'majestic_review_views_final_candidate.json'));E=json.load(open(P/'majestic_actual_ambient_final_snapshots.json'));Opt=json.load(open(P/'MajesticActualReviewOpticalRayPaths.json'));assert V['WholeArtPlacementSHA256']==A['WholeArtPlacementSHA256']
# Actual exact independent old ShelfB terrain conflict still suppressed only
# in prospective art preview; no live behavior or captures changed.
blocked={'ShelfBackgroundSchoolB'}
# Reuse exact source original developer optics and fish conversion helpers.
old=(P/'render_final_rich_views.py').read_text();start=old.index('# Actual native-designed textured Beam analogue.');end=old.index('# Save one corrected portable actual source rich scene')
env={'__file__':str(P/'render_final_rich_views.py'),'bpy':bpy,'math':math,'json':json,'hashlib':hashlib,'sys':sys,'Path':Path,'Vector':Vector,'Matrix':Matrix,'P':P,'OUT':OUT,'WORK':WORK,'S':S,'V':V,'E':E,'Opt':Opt,'blocked':blocked,'args':args,'B':B,'fromB':lambda p:[p.x,p.z,-p.y]};helper=old[start:end].replace("o['PlacementKind']='ActualExistingSourceAmbientSchool_RenderOnly'","o['PlacementKind']=p.get('Kind','ActualExistingSourceAmbientSchool_RenderOnly')");exec(helper,env)
# Actual user-requested warmer stylized habitat contrast, avoid washed-out
# stone/coral. Original optical beam endpoints/directions remain authoritative
# and rays clip real proposed meshes in this PREVIEW, not game lighting edits.
env['styles']={
 'SunlitShelf':(-.12,1.70,(.96,1,.94),.24,(.003,.035,.11,1),(.035,.285,.42,1),(.007,.095,.235,1),.32,180,7400,(1,.88,.72),5300),
 'Rootmaze':(.12,1.60,(.77,.91,1),.26,(.003,.024,.080,1),(.021,.184,.31,1),(.006,.065,.18,1),.39,175,9700,(1,.90,.70),7300),
 'DeepGrotto':(.12,.83,(.53,.76,1),.26,(.002,.012,.050,1),(.008,.079,.16,1),(.006,.044,.13,1),.42,155,11500,(.69,.85,1),9000),
 'SaltglassReach':(.08,1.98,(.90,.97,1),.29,(.006,.044,.145,1),(.030,.275,.39,1),(.008,.11,.25,1),.37,170,9600,(1,.89,.72),7300)}
f=json.load(open(WORK/'ambient_school_review'/'IndependentOptionalAmbientLifecycle.json'));optrow=next(q for q in f['Rows']if q['View']=='Sunlit_LivingShelf'and q['Mode']=='Desktop');optFish=optrow['AtSourceSnapshots'][0]['Fish'];assert optrow['ActualVisibleFrames']==optrow['ActualFrames'] and len(optFish)==6
report={'WholeArtPlacementSHA256':A['WholeArtPlacementSHA256'],'ExactSourceAssemblyProof':str(OUT/'exports'/'MajesticActualSceneAssemblyProof.json'),'BenthicSourceProofSHA256':A['BenthicSourceProofSHA256'],'ActualCameraPlanSHA256':sha(P/'majestic_review_views_final_candidate.json'),'ActualOriginalAmbientAndOpticsSHA256':[sha(P/'majestic_actual_ambient_final_snapshots.json'),sha(P/'MajesticActualReviewOpticalRayPaths.json')],'NativeVerified':False,'NoLiveBehaviorChange':True,'Views':[]}
file=OUT/'exports'/'MajesticWorldActualReviewManifest.json'
if file.exists():
 prev=json.load(open(file));
 if prev.get('WholeArtPlacementSHA256')==report['WholeArtPlacementSHA256'] and prev.get('ActualCameraPlanSHA256')==report['ActualCameraPlanSHA256']:report['Views']=prev['Views']
selected=None
if '--primary' in args:selected={'Sunlit_GroveMajestic','Sunlit_CrownMajestic','Root_ColossalSpire','Salt_WreckAndCoral','Deep_FossilVault','Deep_ColossalCrystalCrown'}
if '--explore' in args:selected={'Sunlit_SeaStackMajestic','Deep_ThermalDistrict','Deep_SeamountGrotto','Deep_PillowBasalt','Sunlit_LivingShelf_ActualSchool'}
individual={a for a in args if any(v['Name']==a for v in V['Views'])}
if individual:selected=individual
full='--full' in args
for v in V['Views']:
 name=v['Name'];
 if selected is not None and name not in selected:continue
 camd=bpy.data.cameras.new('MajesticActualReview_'+name);cam=bpy.data.objects.new('MajesticActualReview_'+name,camd);S.collection.objects.link(cam);cam.location=B(v['Camera']);cam.rotation_euler=(B(v['Target'])-cam.location).to_track_quat('-Z','Y').to_euler();camd.lens=v['Lens'];camd.clip_start=.10;camd.clip_end=1300;S.camera=cam
 lights=env['apply'](v);rays=env['optical_view'](v);fish,groups=env['ambient_view'](v);optional=[]
 if v.get('ExactOptionalIndependentSchoolView'):
  for p in optFish:
   rows,ctr=env['fish_parts'](p['Template']);x=B(p['Right']);y=B([-z for z in p['Z']]);z=B(p['Up']);rot=Matrix(((x.x,y.x,z.x),(x.y,y.y,z.y),(x.z,y.z,z.z))).to_4x4();trans=Matrix.Translation(B(p['Position']))@rot@Matrix.Scale(p['Scale'],4)@Matrix.Translation(-ctr)
   for me,local,k in rows:
    o=bpy.data.objects.new(p['Id']+'__'+k,me);env['F'].objects.link(o);o.matrix_world=trans@local;o['PlacementKind']='ActualOptionalSourceSchoolPreviewOnly';optional.append(o)
  assert len(groups)+1<=3 and len(fish)+len(optional)<=18
 S.cycles.samples=38 if full else 20;S.cycles.adaptive_threshold=.035 if full else .055;S.render.resolution_x=1152 if full else 1024;S.render.resolution_y=648 if full else 576;S.render.resolution_percentage=100;S.render.filepath=str(OUT/'preview'/('Ocean_Majestic_'+name+('_Final'if full else '_Review')+'_Actual.png'));bpy.ops.render.render(write_still=True);fp=Path(S.render.filepath)
 source_group_rows=next(s for s in E['Scenes']if s['Name']==name)['Groups'];existingGroups=[g['Id']for g in source_group_rows if g['Id']in groups and not g.get('OptionalSourcePreviewOnly',False)];optGroups=[g['Id']for g in source_group_rows if g['Id']in groups and g.get('OptionalSourcePreviewOnly',False)];row={'Name':name,'ActualPNG':str(fp),'ImageSHA256':sha(fp),'Dimensions':[S.render.resolution_x,S.render.resolution_y],'SourceActor':v['Actor'],'SourceCamera':v['Camera'],'ActualTarget':v['Target'],'SourceLocalApproach':v['ActualSourceLocalApproach'],'ActualSourceSurfaceRayProof':v.get('ActualArtRayProof'),'ExistingActualSourceSchoolGroups':existingGroups,'OriginalActualVisualFishCount':len(existingGroups)*6,'OptionalExactSourceSchoolGroups':optGroups,'OptionalActualSourceSchool':optrow['Id']if optional else None,'OptionalActualVisualFishCount':len(optional)+len(optGroups)*6,'ActualClippedSourceOptics':len(rays),'Full':full,'Note':'Actual Blender source art preview, not Roblox Studio or live state.'};report['Views']=[q for q in report['Views']if not(q['Name']==name and q['Full']==full)]+[row];file.write_text(json.dumps(report,indent=2));print('MAJESTIC WORLD ACTUAL RENDER',name,'SHA',row['ImageSHA256'],'original fish',len(existingGroups)*6,'optional source fish',len(optional)+len(optGroups)*6,flush=True)
 for o in fish+optional+lights+[x for x,_ in rays]:bpy.data.objects.remove(o,do_unlink=True)
 bpy.data.objects.remove(cam,do_unlink=True)
