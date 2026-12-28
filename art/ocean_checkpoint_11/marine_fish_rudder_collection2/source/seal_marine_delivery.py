"""Exact content-addressed final authored art-only roster + grouped true render.
No native import, catalog activation or gameplay stats."""
from pathlib import Path
import json,hashlib,struct
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();get=lambda p:json.loads(Path(p).read_text())
def rec(p):return {'Path':str(p.relative_to(ROOT)),'SHA256':sha(p),'Bytes':p.stat().st_size}
def raw(path):
 b=path.read_bytes();h,version,n=struct.unpack_from('<4sII',b);assert h==b'glTF' and version==2 and n==len(b)
 j=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]])
 a=j['accessors'];tri=[sum(a[q['indices']]['count']//3 for q in m['primitives'])for m in j['meshes']]
 assert all(0<t<20000 for t in tri) and len(j['skins'])==1 and len(j['animations'])==7
 assert all(not m.get('normalTexture') and 'metallicRoughnessTexture'not in m.get('pbrMetallicRoughness',{}) and m.get('pbrMetallicRoughness',{}).get('metallicFactor',1)==0 for m in j['materials'])
 assert all('bufferView'in x for x in j['images'])
 return sum(tri),max(tri)
order=['Fish_FlameAngelfish_A','Fish_LongnoseHawkfish_A','Fish_OrangeSpottedFilefish_A','Fish_Mandarinfish_A','Fish_BluestripePipefish_A','Fish_BanggaiCardinalfish_A','Fish_HarlequinTuskfish_A']
entries=[];allfiles=[];tiles=[];total=[0,0,0];maxtri=0;clips=poses=eyes=seat=0;maxdev=0;minEye=1.
for key in order:
 d=ROOT/'models'/key;man=d/(key+'_ArtistManifest.json');m=get(man);sp=m['ProposedSpeciesId'];beh=d/(key+'_AllLODs_Verified.json');vv=get(beh);ref=m['Reference'];variants=[]
 allfiles += [man,beh,d/(key+'.blend'),d/'textures'/(key+'_BaseColor.png')]
 for lod in (0,1,2):
  base=key+(''if lod==0 else '_LOD'+str(lod));glb=d/(base+'.glb');stats=d/(base+'_stats.json');reimp=d/(base+'_Verification.json');eye=d/(base+'_EyeTopology_Verified.json');att=d/(base+'_AttachmentWitness.json')
  h=sha(glb);st,rv,ev,av=map(get,(stats,reimp,eye,att));t,mt=raw(glb)
  assert h==st['sha256']==rv['sha256']==ev['sha256']==av['rawSha256']==vv['variants'][lod]['sha256']==m['Variants'][lod]['sha256']
  assert t==st['triangles']==rv['triangles'] and mt==rv['largest_mesh'];assert not av['unconnectedCases'] and av['sampledCases']==28
  assert len(ev['eyes'])==2 and ev['sharedSkullEyePositions']>=8 and len(rv['animations'])==7
  for e in ev['eyes']:minEye=min(minEye,e['visibility']['outward']['fraction'])
  total[lod]+=t;maxtri=max(maxtri,mt);clips+=len(rv['animations']);poses+=sum(a['samples']for a in rv['animations']);eyes+=len(ev['eyes']);seat+=av['sampledCases']
  variants.append({'LOD':lod,'Triangles':t,'MaximumPerMesh':mt,'GLB':rec(glb),'RawAndPoseProof':rec(reimp),'IntegratedEyeProof':rec(eye),'AttachmentWitness':rec(att),'BoneCount':rv['bone_count'],'ActualMeasuredBoundsBlenderXYZ':rv['rest_dims_Blender_X_Y_Z']})
  allfiles.extend([glb,stats,reimp,eye,att])
 assert all(vv['bidirectionalRestSurfaceDeviation'][i]['p95_fraction_length']<.04 for i in (0,1));maxdev=max(maxdev,max(x['p95_fraction_length']for x in vv['bidirectionalRestSurfaceDeviation']))
 img=ROOT/'previews'/(sp+'_ACTUAL_NEAR.png');md=img.with_suffix('.json');r=get(md);assert r['rawSha256']==variants[0]['GLB']['SHA256'] and r['renderSha256']==sha(img)
 allfiles.extend([img,md]);tiles.append((m['DisplayName'],m['ReferenceTaxon'],img))
 entries.append({'ProposedSpeciesId':sp,'Name':m['DisplayName'],'ScientificTaxon':m['ReferenceTaxon'],'ResearchReference':ref,'AuthorLengthStudsNotGameplayStat':m['ArtistLengthStuds'],'ModelKey':key,'AuthorMaster':rec(d/(key+'.blend')),'ArtistManifest':rec(man),'ThreeLODs':variants,'CrossLODProof':rec(beh),'ActualRenderedPreview':rec(img)})
# Actual separately cropped/reframed model previews. No model scale changes.
W=2240;head=100;cellw=560;cellh=466;footer=54;canvas=Image.new('RGB',(W,head+2*cellh+footer),(10,29,43));draw=ImageDraw.Draw(canvas)
font=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');bold=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
F=lambda n,b=False:ImageFont.truetype(str(bold if b else font),n)
draw.text((38,19),'MARINE REEF COLLECTION II',font=F(38,True),fill=(234,248,249));draw.text((40,65),'7 additional original stylized fish  •  Actual Blender model renders',font=F(23),fill=(138,204,211))
for j,(label,taxon,p)in enumerate(tiles):
 x=(j%4)*cellw+(cellw//2 if j>=4 else 0);y=head+(j//4)*cellh
 im=Image.open(p).convert('RGB');assert im.size==(560,400);canvas.paste(im,(x,y))
 draw.rectangle((x+11,y+401,x+cellw-11,y+cellh-3),fill=(12,38,51))
 draw.text((x+28,y+407),label,font=F(27,True),fill=(240,251,249));draw.text((x+29,y+439),taxon,font=F(16),fill=(145,196,202))
draw.text((38,head+2*cellh+17),'Source artwork review • camera framing normalized for each fish • not a native Roblox screenshot',font=F(20),fill=(141,184,194))
contact=ROOT/'previews'/'ACTUAL_MARINE_REEF_COLLECTION_7.png';canvas.save(contact,optimize=True)
allfiles.append(contact);allfiles.extend([ROOT/'source'/n for n in ['build_marine_fish.py','shared_authoring_primitives.py','verify_marine_glb.py','verify_marine_eyes.py','verify_marine_attachments.py','render_actual_marine.py','seal_marine_delivery.py']])
out={'Schema':'OriginalMarineFishSourceArtDeliveryV1','SourceOnly':True,'NativeStudioVerified':False,'NoGameCatalogBalanceSpawnLootOrAuthorityChange':True,'Species':entries,'SpeciesCount':len(entries),'RawGLBCount':21,'NearLOD1LOD2TriangleTotals':total,'MaximumSingleImportedMeshTriangles':maxtri,'ActualCleanImportedActionLoops':clips,'MeasuredDensePoseSamples':poses,'ActualEyeTopologyVerifiedCaps':eyes,'MinimumActualOutwardEyeVisibility':minEye,'ActualAttachmentConnectivityRestAndAnimationSamples':seat,'AllActualAttachedGeometrySampledZeroDisconnected':True,'WorstBidirectionalLOD95DeviationFractionOfArtistLength':maxdev,'OriginalBroadPigmentTexturesNoPhotorealScaleMaps':True,'ActualGroupedNearGLBContactSheet':rec(contact),'ExactIntendedFiles':[rec(p)for p in allfiles]}
(ROOT/'MARINE_REEF_7_ART_DELIVERY_MANIFEST.json').write_text(json.dumps(out,indent=2)+'\n')
print('FINAL MARINE ART',len(entries),total,maxtri,clips,poses,eyes,seat,maxdev,sha(contact),sha(ROOT/'MARINE_REEF_7_ART_DELIVERY_MANIFEST.json'))
