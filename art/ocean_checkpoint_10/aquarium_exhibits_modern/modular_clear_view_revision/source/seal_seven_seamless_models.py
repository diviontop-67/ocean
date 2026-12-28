"""Exact additive artist-source transfer whitelist for seven current seamless
aquarium models after fresh raw reimport and actual grouped source render.
Never replaces any older accepted/checkpoint art path or native assets."""
from pathlib import Path
import json,hashlib
R=Path(__file__).resolve().parents[1];A=R.parent/'starter_a_clear_view_revision';P=R.parent
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
files=[];models=[]
def item(p):
    p=Path(p);row={'File':str(p.relative_to(P)),'SHA256':sha(p),'Bytes':p.stat().st_size};files.append(row);return row
contact=R/'preview/Seven_Seamless_Aquarium_Tanks_Actual_Contact_Raw.png';cp=contact.with_suffix('.json');view=json.load(open(cp));assert view['ActualContactRawRenderSHA256']==sha(contact);views={r['TankId']:r for r in view['Rows']}
for tid in ('TankStarterA','TankStarterB','TankStarterC','TankReefA','TankReefB','TankBrineA','TankBrineB'):
    if tid=='TankStarterA':
        base=A;mp=A/'STARTERA_ARTIST_MANIFEST.json';pf=A/'STARTERA_FRESH_REIMPORT_GEOMETRY_PROOF.json';blend=A/'models/StarterA_EditableMaster.blend'
        gen=A/'source/build_starter_a_seamless.py';root=A;m=json.load(open(mp));p=json.load(open(pf));assert p['VerifiedManifestSHA256']==sha(mp)and m['SourceGeneratorSHA256']==sha(gen)
        count=m['PieceCount'];n=p['ActualFreshGLBs'];assert len(m['PaidCompletionPieceIds'])==count
    else:
        base=R/'models'/tid;mp=base/(tid+'_ARTIST_MANIFEST.json');pf=base/(tid+'_FRESH_REIMPORT_GEOMETRY_PROOF.json');blend=base/(tid+'_EditableMaster.blend');root=R
        gen=R/'source'/('build_starter_bc_seamless.py'if tid in ('TankStarterB','TankStarterC')else'build_reef_brine_seamless.py')
        m=json.load(open(mp));p=json.load(open(pf));assert m['GeneratorSHA256']==sha(gen)and p['ManifestSHA256']==sha(mp)
        count=len(m['IndependentPieceIds']);n=p['ActualFreshRawGLBs']
    assert m['NoOpaqueMiddleViewingFaceSupports']and m['InvisibleFlushPaneCapAlpha']==0 and m['ClearGlassAlpha']==.022
    for path in (mp,pf,blend):item(path)
    for tier in ('Near','LOD1'):
        for q in list(m[tier]['Pieces'].values())+[m[tier]['AssembledProofOnly']]:
            r=item(root/q['File']);assert r['SHA256']==q['SHA256']
    assert views[tid]['ActualManifestSHA256']==sha(mp)and views[tid]['ActualGeometryProofSHA256']==sha(pf) and views[tid]['ActualSourceGLBSHA256']==m['Near']['AssembledProofOnly']['SHA256']
    models.append({'TankId':tid,'PaidPieceCount':count,'ActualFreshRawGLBs':n,'ActualNearTriangles':m['Near']['Triangles'],'ActualLOD1Triangles':m['LOD1']['Triangles'],'MaximumActualLeafTriangles':max(m['Near']['MaxLeafTriangles'],m['LOD1']['MaxLeafTriangles']),'ManifestFile':str(mp.relative_to(P)),'ManifestSHA256':sha(mp),'ActualProofFile':str(pf.relative_to(P)),'ActualProofSHA256':sha(pf),'ActualNearGLBFile':str((root/m['Near']['AssembledProofOnly']['File']).relative_to(P)),'ActualNearGLBSHA256':m['Near']['AssembledProofOnly']['SHA256'],'ActualLOD1GLBSHA256':m['LOD1']['AssembledProofOnly']['SHA256'],'AllOldWetPrismPreserved':True,'NoOpaqueCentralViewingSupport':True,'ActualPreviewGroupRow':tid})
for p in (A/'source/build_starter_a_seamless.py',A/'source/verify_starter_a_seamless.py',R/'source/build_starter_bc_seamless.py',R/'source/build_reef_brine_seamless.py',R/'source/verify_seamless_modular_tanks.py',R/'source/render_actual_verified_fish_context.py',R/'source/render_seven_seamless_actual_contact.py',R/'source/verify_actual_flush_panel_caps.py',R/'reports/ACTUAL_SEAMLESS_GLASS_CAP_GEOMETRY_PROOF.json',R/'source/seal_seven_seamless_models.py',contact,cp,R/'SEAMLESS_AQUARIUM_SOURCE_HANDOFF.md'):item(p)
assert sum(x['PaidPieceCount']for x in models)==205 and sum(x['ActualFreshRawGLBs']for x in models)==424
assert max(x['MaximumActualLeafTriangles']for x in models)<20000 and all(x['ActualLOD1Triangles']<x['ActualNearTriangles']for x in models)
assert len({x['File']for x in files})==len(files)
manifest=R/'SEVEN_SEAMLESS_AQUARIUM_SOURCE_MANIFEST.json';manifest.write_text(json.dumps({'SourceOnly':True,'NoNativeImportsOrPublishedIds':True,'NoRuntimeEconomyOrPriceChange':True,'PriorArtworkRetained':True,'ExactPaidPieces':205,'ActualFreshRawGLBs':424,'ExactPlanSHA256':'76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879','ExactPaidKitSHA256':'909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604','ActualGroupedPreviewSHA256':sha(contact),'Actual112PaneRawFlushCapGeometryProofSHA256':sha(R/'reports/ACTUAL_SEAMLESS_GLASS_CAP_GEOMETRY_PROOF.json'),'Models':models},indent=2)+'\n');item(manifest)
allow=R/'SEVEN_SEAMLESS_AQUARIUM_TRANSFER_ALLOWLIST.json';allow.write_text(json.dumps({'SourceOnly':True,'NoOlderAssetOverwrite':True,'RootFinalVisualReviewRequired':True,'Count':len(files),'ExactBytes':sum(x['Bytes']for x in files),'Files':files},indent=2)+'\n')
print('SEVEN SEAMLESS',sha(manifest),sha(allow),len(files),sum(x['Bytes']for x in files),flush=True)
