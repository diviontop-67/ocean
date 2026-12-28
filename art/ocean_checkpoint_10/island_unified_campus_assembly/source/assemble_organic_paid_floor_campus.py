"""Actual source-only six-plot campus presentation: original verified common
market, exact neutral safety apron, and optionally owner-confirmed purchased
full exterior architecture proof GLB. Never activates or grants building
pieces, no private paid floor/tank/fixture/owner badge invented."""
from pathlib import Path
import bpy,math,json,hashlib,sys
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parents[1];ART=P.parent;C=ART/'island_public_market_completion';N=ART/'aquarium_neutral_safety_apron';A=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else[];mode=A[0]if A else'neutral';sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();get=lambda p:json.loads(Path(p).read_text());B=lambda p:Vector((p[0],-p[2],p[1]));unified=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';u=get(unified);cm=C/'reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json';common=get(cm);artman=C/'PUBLIC_MARKET_COMMON_ART_DELIVERY_MANIFEST.json';neutralman=N/'NEUTRAL_SAFETY_APRON_MODEL_MANIFEST.json';old=ART/'island_village_refit/VILLAGE_LAYOUT_SOURCE_PLAN.json';p=get(old);assert u['PlotSize']==[72,82] and u['BuildingRectXZ']==[-34,-34,34,36] and len(p['Plots'])==6
S=ART/'island_organic_shoreline_kit';coastm=S/'reports/ACTUAL_ORGANIC_COMMON_ISLAND_ASSEMBLY_MANIFEST.json';coast=get(coastm);base=S/'models/ActualOrganicCommonIslandAssembly.blend';assert sha(base)==coast['ArtistSceneSHA256'] and coast['ActualArtistRootModelPlacementCount']==62 and coast['ExactPreviousCommonAssemblyManifestSHA256']==sha(cm);assert common['ActualModelPlacementCount']==59 and sha(cm)==get(artman)['ExactAssemblySourceManifest']['SHA256'];neutral=N/'models/AquariumNeutralSafetyApron.glb';np=get(neutralman);assert sha(neutral)==np['Variants'][0]['ExactActualModelFiles'][1]['SHA256'];assert np['ExactCanonicalNativePlotPhysicalDimensions']==[72,.34,82]
shell=None;shellsha=None;floorBind=None;floorPath=None;floorSHA=None;floorRows=[];signRows=[];fixtureBind=None;fixturePath=None;fixtureSHA=None;signPieces=[]
if mode=='confirmed_shell_paid_floor_preview':
 assert len(A) in (5,7),'Explicit root-confirmed shell and individually purchased floor and optional fixture binding paths/hashes required';shell=Path(A[1]);shellsha=A[2];assert Path(shell).is_file()and sha(shell)==shellsha;assert str(shell).endswith('UnifiedModernAquariumShell_AssemblyProofOnly.glb'),'Only verified purchased architecture proof grouping allowed';assert shell.parent.parent.name in ('aquarium_unified_shell','aquarium_unified_shell_entrance_final'), 'Only explicit known shell-edition sources'
 floorPath=Path(A[3]);floorSHA=A[4];assert floorPath.is_file()and sha(floorPath)==floorSHA;floorBind=get(floorPath);assert floorBind['AllVisiblePiecesRemainSeparatelyPaid'] and floorBind['TotalPaidFloorPlacements']==160 and floorBind['LayoutSHA256']==sha(unified);assert len({q['PieceId']for q in floorBind['Pieces']})==160;assert sum(q['Category']=='IndividualFloorTile' for q in floorBind['Pieces'])==128
 if len(A)==7:
  fixturePath=Path(A[5]);fixtureSHA=A[6];assert fixturePath.is_file()and sha(fixturePath)==fixtureSHA;fixtureBind=get(fixturePath);assert fixtureBind['LayoutSHA256']==sha(unified)and fixtureBind['NativeAssetIdsAbsent'];signPieces=[r for r in fixtureBind['Pieces']if r['PieceId']in ('Service:OwnerBadgeFrame','Service:OwnerBadgePlate')];assert len(signPieces)==2 and fixtureBind['ArrivalIdentityRevision']['StaticIdentity']=='AQUARIUM'
else:raise RuntimeError('Only explicit confirmed paid floor preview mode supported')
bpy.ops.wm.open_mainfile(filepath=str(base));s=bpy.context.scene;col=bpy.data.collections.new('ActualSixCanonicalPlotPreviews_NoNativeActivation');s.collection.children.link(col);templates={};new=[]
def load(f):
 before=set(s.objects);bpy.ops.import_scene.gltf(filepath=str(f));bpy.context.view_layer.update();objects=[o for o in s.objects if o not in before];meshes=[(o.data,o.matrix_world.copy(),o.name)for o in objects if o.type=='MESH'];pts=[M@v.co for data,M,n in meshes for v in data.vertices];assert pts and meshes
 # Actual native/runtime XYZ, +Y up, derived from actual Blender glTF.
 q=[(v.x,v.z,-v.y)for v in pts];bounds=[[min(x[i]for x in q)for i in range(3)],[max(x[i]for x in q)for i in range(3)]];[bpy.data.objects.remove(o,do_unlink=True)for o in objects];templates[f]=(meshes,bounds);return bounds
nb=load(neutral);assert max(abs(nb[0][0]+36),abs(nb[0][2]+41),abs(nb[1][0]-36),abs(nb[1][2]-41))<.002,nb
sb=None
if shell:
 sb=load(shell);assert sb[0][0]>=-34.03 and sb[1][0]<=34.03 and sb[0][2]>=-34.03 and sb[1][2]<=36.03,(shell,sb)
 # Native installation remains prohibited: source whole proof GLB is only
 # a convenient exact open-architecture artist inspection assembly.
def place(f,slot,tag,piece=None):
 x,y,z=slot['Center'];pos=[x,y-p['GroundY'],z];yaw=slot['Yaw'];M=Matrix.Translation(B(pos))@Matrix.Rotation(math.radians(yaw),4,'Z');meshes,bounds=templates[f]
 if piece:
  loc=piece['PlacementPlotLocalXYZ'];pyaw=piece['YawDegrees'];scale=piece['Scale'];assert pyaw==0 and scale==1;M=M@Matrix.Translation(B(loc))@Matrix.Rotation(math.radians(pyaw),4,'Z')@Matrix.Scale(scale,4)
 for data,local,n in meshes:
  o=bpy.data.objects.new(slot['Id']+'_'+tag+'_'+n,data);col.objects.link(o);o.matrix_world=M@local
 row={'PlotId':slot['Id'],'Tag':tag,'ActualRawGLBSHA256':sha(f),'Path':str(f.relative_to(ART))if f.is_relative_to(ART)else str(f),'ExactCanonicalPlotCenter':slot['Center'],'PlacementRootNormalizedRobloxXYZ':pos,'YawDegrees':yaw,'Scale':1,'ActualRawLocalBoundsXYZ':bounds,'NoNativeOrGameplayActivation':True}
 if piece:
  v=M.translation;row.update({('PaidSignPieceId' if piece['PieceId']in ('Service:OwnerBadgeFrame','Service:OwnerBadgePlate')else'PaidFloorPieceId'):piece['PieceId'],'ExactSourceCategory':piece['Category'],'ExactRoomId':piece['RoomId'],'ExactSourceNearAssetKey':piece['NearAssetKey'],'ExactPlotLocalPlacementXYZ':piece['PlacementPlotLocalXYZ'],'ExactPlotLocalYawDegrees':piece['YawDegrees'],'ExactNormalizedComposedWorldXYZ':[v.x,v.z,-v.y],'ActualExactComposedMatrixBlender':[list(x)for x in M],'ExistingDependenciesRemainSeparatelyPaid':piece['RequiresAll'],'PreviewOnlyNoFreeGrant':True});(signRows if piece['PieceId']in ('Service:OwnerBadgeFrame','Service:OwnerBadgePlate')else floorRows).append(row)
 new.append(row)
rawPaths={};floorBounds=[]
for piece in floorBind['Pieces']:
 k=piece['NearAssetKey'];r=floorBind['RawMeshes'][k];assert r['SHA256']==piece['NearSHA256'] and r['NativeAssetId'] is None and piece['ActualNativeAssetId'] is None
 f=(floorPath.parent.parent/r['Path']).resolve();assert f.is_relative_to(ART.resolve()) and sha(f)==r['SHA256'];rawPaths[k]=f
 if f not in templates:load(f)
 _,bb=templates[f];a,b=bb;loc=piece['PlacementPlotLocalXYZ'];rect=piece['RectXZ'];world=[a[0]+loc[0],a[2]+loc[2],b[0]+loc[0],b[2]+loc[2]];assert all(abs(x-y)<.025 for x,y in zip(world,rect)),(piece['PieceId'],world,rect)
 top=b[1]+loc[1];bottom=a[1]+loc[1]
 if piece['Category']=='IndividualFloorTile':assert abs(top-.10)<.002 and abs(bottom-.04)<.002,(piece['PieceId'],bottom,top)
 else:assert abs(top-.04)<.002,(piece['PieceId'],bottom,top)
 floorBounds.append({'PieceId':piece['PieceId'],'ActualLocalFloorYBounds':[bottom,top],'ExactRectXZ':rect,'ExactRawSHA256':r['SHA256']})
signPaths={}
for r in signPieces:
 k=r['NearAssetKey'];a=fixtureBind['RawMeshes'][k];f=(fixturePath.parent.parent/a['RelativeFile']).resolve();assert f.is_relative_to(ART.resolve()) and sha(f)==r['NearSHA256']==a['SHA256'] and a['ActualNativeAssetId'] is None;bb=load(f);assert len(bb)==2 and all(abs(x-y)<.002 for br,ar in zip(bb,a['BoundsRobloxXYZ'])for x,y in zip(br,ar));signPaths[k]=f
for slot in p['Plots']:
 place(neutral,slot,'NeutralUnpaidSafetyApron')
 place(shell,slot,'FullyPurchasedExteriorArchitectureInspectionOnly')
 for piece in floorBind['Pieces']:place(rawPaths[piece['NearAssetKey']],slot,'SeparatelyPurchasedActualFloorInspectionOnly',piece)
 for r in signPieces:place(signPaths[r['NearAssetKey']],slot,'SeparatelyPurchasedActualArrivalSignInspectionOnly',r)
assert len(signRows)==6*len(signPieces)
assert len(floorRows)==960 and len({(r['PlotId'],r['PaidFloorPieceId'])for r in floorRows})==960

s.update_tag();bpy.context.view_layer.update();name='ActualOrganicIslandSixUnifiedCampus_'+shellsha[:10]+'_ProofOnly';out=P/'models'/(name+'.blend');bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True);data={'Schema':'ActualSixPlotCampusExteriorSourcePreviewV1','Mode':mode,'NoNativeOrGameAuthorityChange':True,'NoPaidItemGrant':True,'SourceCommonSceneExactSHA256':sha(base),'SourceCommonArtManifestExactSHA256':sha(artman),'SourceNeutralSafetyApronManifestExactSHA256':sha(neutralman),'SourceUnifiedPlanExactSHA256':sha(unified),'ActualApprovedShellProofRawSHA256IfPresent':shellsha,'ExactSeparatelyPurchasedFloorBindingSHA256':floorSHA,'ExactSeparatelyPurchasedSignBindingSHA256':fixtureSHA,'ActualSeparatelyPurchasedArrivalSignParts':len(signRows),'NoFabricatedPrivateOwnerNames':True,'ActualIndividuallyPurchasedFloorPartPlacements':len(floorRows),'ActualSeparatePaidFloorPartsPerPlot':160,'AllVisiblePaidFloorLayersActualSourceOnly':floorBounds,'NoPaidTankFixtureOwnerNameFabrication':True,'SourceActualCommonPlacementCount':62,'ExactOrganicCommonAssemblyManifestSHA256':sha(coastm),'NoNewIslandCollisionOrLandAuthority':True,'NewActualPlotPlacements':new,'ActualSourceSceneSHA256':sha(out),'VisualOnlyFullyPurchasedExteriorAndPaidFloorArtistScale':True,'PrivateOwnerStatesNotSimulated':True,'NativeStudioScreenshot':False};(P/'reports'/(name+'_MANIFEST.json')).write_text(json.dumps(data,indent=2)+'\n');print('ACTUAL_SIX_PLOT_CAMPUS',mode,len(new),nb,sb,sha(out),flush=True)
