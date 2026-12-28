"""Deterministic source artifact ledger. Run only after actual model, eye and
current-motion geometry proofs exist; no native claims or gameplay IDs."""
from pathlib import Path
import json,hashlib,struct,numpy as np,sys
ROOT=Path(__file__).resolve().parents[1]
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
rows=[]
def geom_key(path):
 raw=path.read_bytes();n=struct.unpack_from('<I',raw,12)[0];g=json.loads(raw[20:20+n]);off=20+n;blen=struct.unpack_from('<I',raw,off)[0];buf=raw[off+8:off+8+blen]
 verts=[]
 for mesh in g['meshes']:
  for primitive in mesh['primitives']:
   a=g['accessors'][primitive['attributes']['POSITION']];v=g['bufferViews'][a['bufferView']];assert a['componentType']==5126 and a['type']=='VEC3';start=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',12)
   vs=np.ndarray(shape=(a['count'],3),dtype='<f4',buffer=buf,offset=start,strides=(stride,4)).astype(np.float64);verts.append(vs)
 p=np.concatenate(verts);center=(p.min(axis=0)+p.max(axis=0))*.5;L=np.max(p[:,0])-np.min(p[:,0]);assert L>0
 y=np.rint((p-center)/L*100000).astype(np.int64);keys=sorted(set(tuple(q)for q in y));return hashlib.sha256(repr(keys).encode()).hexdigest()
for manifestpath in sorted((ROOT/'models').glob('*/*_ArtistManifest.json')):
 a=json.load(manifestpath.open());folder=manifestpath.parent; verified_lod=json.load((folder/(folder.name+'_AllLODs_Verified.json')).open());assert len(verified_lod['variants'])==3
 variants=[]
 for j,r in enumerate(a['Variants']):
  name=r['variant'];p=folder/(name+'.glb');h=SHA(p);assert h==r['sha256']
  q=json.load((folder/(name+'_Verification.json')).open());e=json.load((folder/(name+'_EyeTopology_Verified.json')).open());m=json.load((folder/(name+'_CurrentMotionFit_Verified.json')).open())
  assert q['sha256']==e['sha256']==m['SHA256']==h and q['largest_mesh']<20000 and len(q['animations'])==7 and m['ActualWeightedPoses']==512 and m['ActualExhibitWeightedPoses']==192
  assert set(m['StarterTankCases'])=={'Small','Standard','Large'} and min(min(k['SampledPoseIndependentOrbitMarginWithExtraReserveXYZ'])for k in m['StarterTankCases'].values())>0
  variants.append({'Key':name,'File':str(p.relative_to(ROOT)),'SHA256':h,'Bytes':p.stat().st_size,'Triangles':q['triangles'],'MaxLeafTriangles':q['largest_mesh'],'Bones':q['bone_count'],'Loops':len(q['animations']),'FreshRigProofSHA256':SHA(folder/(name+'_Verification.json')),'EyeProofSHA256':SHA(folder/(name+'_EyeTopology_Verified.json')),'MotionFitProofSHA256':SHA(folder/(name+'_CurrentMotionFit_Verified.json')),'ActualRestDimsRobloxXYZ':m['ActualRestDimsRobloxXYZ'],'MaxSampledSphereRadius':m['ActualMaxAllStateSphereRadius'],'MaxSampledHorizontalRadius':m['ActualMaxAllStateHorizontalRadius'],'MaxSampledHalfHeight':m['ActualMaxAllStateHalfHeight'],'MinimumConservativeSampledStarterMargins':min(min(k['SampledPoseIndependentOrbitMarginWithExtraReserveXYZ'])for k in m['StarterTankCases'].values()),'NormalizedRawGeometrySHA256':geom_key(p)})
 assert variants[0]['Triangles']>variants[1]['Triangles']>variants[2]['Triangles']
 rows.append({'ProposedSpeciesId':a['ProposedSpeciesId'],'DisplayName':a['DisplayName'],'ReferenceTaxon':a['ReferenceTaxon'],'Reference':a['Reference'],'ArtistLengthStuds':a['ArtistLengthStuds'],'ArtistManifestSHA256':SHA(manifestpath),'EditableMasterSHA256':SHA(folder/(folder.name+'.blend')),'OriginalAtlasSHA256':a['OriginalAtlasSHA256'],'SourceOnly':True,'NativeVerified':False,'Variants':variants})
assert len(rows)==11 and len(set(r['Variants'][0]['NormalizedRawGeometrySHA256']for r in rows))==11
flat=[v for r in rows for v in r['Variants']];assert len(flat)==33 and len(set(v['SHA256']for v in flat))==33
result={'SourceOnly':True,'NativeStudioVerified':False,'NoLiveCatalogSpawnLootPriceOrAuthority':True,'Original11ArtistFamilies':rows,
 'FamilyCount':11,'FreshSkinnedGLBs':33,'ExactClipLoops':sum(v['Loops']for v in flat),'ActualWeightedSourceAnglesPoses':33*512,'ActualExhibitWeightedPoses':33*192,'StarterTankSizeVariantCases':33*3,'MaxLeafTriangles':max(v['MaxLeafTriangles']for v in flat),'UniqueNearNormalizedGeometryFingerprints':11,'MinConservativeSampledStarterMargin':min(v['MinimumConservativeSampledStarterMargins']for v in flat),
 'SharedOriginalAuthoringPrimitivesSHA256':SHA(ROOT/'source/shared_authoring_primitives.py'),'NewGeometryAndAtlasGeneratorSHA256':SHA(ROOT/'source/build_starter_fish.py'),'ReferenceDesignSHA256':SHA(ROOT/'STARTER_FISH_REFERENCE_DESIGN.md'),'ActualCurrentLuauSamplesSHA256':SHA(ROOT/'ACTUAL_CURRENT_FALLBACK_AND_TANK_FITS.json')}
p=ROOT/'STARTER_FISH_ACTUAL_SEALED_MANIFEST.json';p.write_text(json.dumps(result,indent=2)+'\n');print('SEALED STARTER',len(rows),len(flat),result['ExactClipLoops'],result['ActualWeightedSourceAnglesPoses'],result['MinConservativeSampledStarterMargin'],SHA(p))
