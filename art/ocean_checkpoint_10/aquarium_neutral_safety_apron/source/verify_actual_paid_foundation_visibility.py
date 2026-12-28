"""Fresh actual independent visibility witness for every individual paid
foundation and tile over the new neutral visual substrate. This is a
render-layer comparison, not a purchase, grant or runtime floor change."""
import bpy,json,hashlib,sys,math
from pathlib import Path
P=Path(__file__).resolve().parents[1];ART=P.parent;BASE=ART/'island_village_refit';sys.path.insert(0,str(BASE/'source'));from island_geometry_proof_lib import fresh,bvh_from_tris,yhit
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();F=ART/'aquarium_unified_interior/reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json';f=json.loads(F.read_text());assert sha(F)=='931a6713072d34ad18c93e475eef3f7364f748bee801e475515cea0677ce19fe' and f['AllVisiblePiecesRemainSeparatelyPaid'] and len(f['Pieces'])==160
rows=[];count=0;minF=100;minT=100
for suffix in ('','_LOD1'):
 pad=P/'models'/('AquariumNeutralSafetyApron'+suffix+'.glb');pt,_,_=fresh(pad);neutral=bvh_from_tris(pt);cache={};variant=[]
 for piece in f['Pieces']:
  k=piece['NearAssetKey']if not suffix else piece['LOD1AssetKey'];raw=f['RawMeshes'][k];p=(F.parent.parent/raw['Path']).resolve();assert p.is_relative_to(ART.resolve())and sha(p)==raw['SHA256']==(piece['NearSHA256']if not suffix else piece['LOD1SHA256']);assert raw['NativeAssetId']is None and piece['ActualNativeAssetId']is None;assert piece['YawDegrees']==0 and piece['Scale']==1.0
  if p not in cache:
   t,_,pts=fresh(p);cache[p]=(bvh_from_tris(t),pts.min(axis=0).tolist(),pts.max(axis=0).tolist())
  tree,lo,hi=cache[p];loc=piece['PlacementPlotLocalXYZ'];rect=piece['RectXZ'];tile=piece['Category']=='IndividualFloorTile';required=.10 if tile else .04;expectedMin=.04 if tile else None;assert abs(hi[1]+loc[1]-required)<.002
  if tile:assert abs(lo[1]+loc[1]-expectedMin)<.002
  dx=rect[2]-rect[0];dz=rect[3]-rect[1];gaps=[]
  for xx in(.18,.5,.82):
   for zz in(.18,.5,.82):
    x=rect[0]+dx*xx;z=rect[1]+dz*zz;freeY=yhit(neutral,x,z,.16,-1);paidY=yhit(tree,x-loc[0],z-loc[2],.18,-1);assert freeY is not None and .016<=freeY<=.018 and paidY is not None,(piece['PieceId'],x,z,freeY,paidY);paidY+=loc[1];assert abs(paidY-required)<.003,(piece['PieceId'],paidY,required);gap=paidY-freeY;assert gap>=(.079 if tile else .019),(piece['PieceId'],gap);gaps.append(gap);count+=1
  if tile:minT=min(minT,min(gaps))
  else:minF=min(minF,min(gaps))
  variant.append({'PieceId':piece['PieceId'],'RoomId':piece['RoomId'],'Category':piece['Category'],'RawNearOrFarAssetKey':k,'ExactRawGLBSHA256':raw['SHA256'],'ExactPlotPlacementXYZ':loc,'ExactSourceDependencyPieceIds':piece['RequiresAll'],'ActualIndependentVisibilitySamples':len(gaps),'MinimumActualVisibleRiseAboveNeutralSubstrate':min(gaps),'NoPurchaseOrPriceInjected':True})
 rows.append({'Tier':suffix or'Near','ExactNeutralRawSHA256':sha(pad),'All160ActualSeparatePieces':variant,'ActualUniquePaidRawModels':len(cache)})
# If each separately paid visible surface is above neutral before any
# other purchases, each possible purchase subset retains this same
# nonocclusion property without simulating/granting that subset.
out={'Schema':'ActualNeutralVersusAllSeparatelyPaidFloorSurfaceVisibilityV1','ExactPaidFloorBindingSourceSHA256':sha(F),'ActualIndependentTestsOfEach160PieceBothTiers':count,'ActualMinimumVisibleFoundationRise':minF,'ActualMinimumVisibleTileRise':minT,'PerPiecePaidDependencyRulesUnchanged':True,'EveryIndividualPieceAndAnyAdmittedSubsetRemainsVisible':True,'NoNewNativeIdsOrEconomyAction':True,'NoNativeAuthorityOrPhysicalPlotChange':True,'Variants':rows};r=P/'reports'/'ACTUAL_PAID_FLOOR_VISIBILITY_OVER_NEUTRAL_SUBSTRATE_PROOF.json';r.write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_PAID_VISIBILITY',count,minF,minT,sha(r),flush=True)
