"""Actual common world-only art with exact former scene and new landscape
geometry. Native footprint/collision unchanged, no private construction."""
from pathlib import Path
import bpy,json,hashlib,math
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parents[1];ART=P.parent;C=ART/'island_public_market_completion';sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();load=lambda p:json.loads(Path(p).read_text())
m=C/'reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json';cm=load(m);base=C/'models/ActualCommonIslandPublicMarket_Assembly.blend';assert sha(base)==cm['ArtistSceneSHA256'] and cm['ActualModelPlacementCount']==59
bpy.ops.wm.open_mainfile(filepath=str(base));s=bpy.context.scene;col=bpy.data.collections.new('OrganicShorelineVisualOnly_NoCollider');s.collection.children.link(col);rows=[]
# Remove only the 14 exact previous decorative copies of this raw Palm GLB;
# reconstruct identical eight and six approved corrected candidate transforms.
reseat=P/'reports'/'ACTUAL_INHERITED_SIX_PALM_RESEAT_PROPOSAL.json';rr=load(reseat);assert rr['ExactOldCommonArtistAssemblyManifestSHA256']==sha(m) and rr['ExactOrganicPlanSHA256']==sha(P/'ORGANIC_SHORELINE_EXACT_PLAN.json');moves={tuple(q['ExactOriginalNativePositionNormalizedRobloxXYZ']):q for q in rr['SixCandidateRows']};assert len(moves)==6
palms=[r for r in cm['ActualGLBPlacements']if r['Tag']=='NativePalm'];assert len(palms)==14;pf=ART/palms[0]['ExactRelativeGLBPath'];assert sha(pf)==palms[0]['SHA256'];old=[o for o in s.objects if o.name.startswith('NativePalm_')];before=set(s.objects);bpy.ops.import_scene.gltf(filepath=str(pf));bpy.context.view_layer.update();obs=[o for o in s.objects if o not in before];meshes=[(o.data,o.matrix_world.copy(),o.name)for o in obs if o.type=='MESH'];assert len(old)==14*len(meshes),(len(old),len(meshes));[bpy.data.objects.remove(o,do_unlink=True)for o in old+obs];placed=[]
for r in palms:
 pp=r['PositionNormalizedRobloxXYZ'];q=moves.get(tuple(pp));pos=q['ProposedArtistOnlyPositionNormalizedRobloxXYZ']if q else pp;yaw=r['YawDegrees'];sc=r['Scale'];assert not q or (q['ExactYawDegreesUnchanged']==yaw and q['ExactUniformScaleUnchanged']==sc)
 M=Matrix.Translation(Vector((pos[0],-pos[2],pos[1])))@Matrix.Rotation(math.radians(yaw),4,'Z')@Matrix.Scale(sc,4)
 for data,local,n in meshes:o=bpy.data.objects.new('NativePalm_ReseatedSource_'+n,data);col.objects.link(o);o.matrix_world=M@local
 placed.append({'OriginalSourceRoot':pp,'ExactNewArtistRoot':pos,'RawSHA256':sha(pf),'YawDegrees':yaw,'Scale':sc,'CandidateRelocated':bool(q)})
assert sum(r['CandidateRelocated']for r in placed)==6

for name in ('IslandOrganicShoreSand','IslandCoastalRockEdgeArt','IslandOrganicGardenAccents'):
 f=P/'models'/(name+'.glb');a=load(P/'reports'/(name+'_authored.json'));assert a['ExactGLBSHA256']==sha(f);before=set(s.objects);bpy.ops.import_scene.gltf(filepath=str(f));bpy.context.view_layer.update();obs=[o for o in s.objects if o not in before];roots=[o for o in obs if o.parent is None];assert len(roots)==1 and max(abs(x)for x in roots[0].matrix_world.translation)<1e-5
 for o in obs:
  for k in list(o.users_collection):k.objects.unlink(o)
  col.objects.link(o)
 rows.append({'ExactRawGLBRelativeToArt':str(f.relative_to(ART)),'ExactRawSHA256':sha(f),'PlacementNormalizedRobloxXYZ':[0,0,0],'YawDegrees':0,'ActualAuthoredRowCount':len(a['ActualRows']),'ActualTriangles':a['TotalTriangles'],'NoNewColliderOrRuntimeAuthority':True})
bpy.context.preferences.filepaths.save_version=0;output=P/'models'/'ActualOrganicCommonIslandAssembly.blend';bpy.ops.wm.save_as_mainfile(filepath=str(output),compress=True);d={'Schema':'ActualOrganicCommonIslandAssemblyV1','ExactPreviousCommonSceneSHA256':sha(base),'ExactPreviousCommonAssemblyManifestSHA256':sha(m),'PreviousActualModelPlacementCount':59,'NewActualThreeLandscapeModelPlacements':rows,'ActualArtistRootModelPlacementCount':62,'ActualGroundedShorelineAndGardenPockets':82,'ExactSixPalmReseatSourceProposalSHA256':sha(reseat),'ActualFourteenOriginalPalmRawPlacementsWithSixCorrections':placed,'OnlyArtistReseatNoCommittedSourceChange':True,'ArtistSceneSHA256':sha(output),'SourceOnlyNoNativeOrNewPaidPlotConstruction':True};(P/'reports'/'ACTUAL_ORGANIC_COMMON_ISLAND_ASSEMBLY_MANIFEST.json').write_text(json.dumps(d,indent=2)+'\n');print('ACTUAL_ORGANIC_COMMON_SCENE',sha(output),flush=True)
