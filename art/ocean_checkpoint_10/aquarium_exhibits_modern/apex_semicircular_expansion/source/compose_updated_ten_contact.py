"""Preserve all exact previous nine display pixels; replace only Apex card
with two current actual source views, non-generative denoise documented."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageChops
import json,hashlib
R=Path(__file__).resolve().parents[1];P=R.parent/'modular_clear_view_revision/preview';A=R.parents[1];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
prior=P/'Ten_Seamless_Aquarium_Exhibits_Actual_Contact.png';pm=prior.with_suffix('.json');old=json.loads(pm.read_text());assert sha(prior)==old['ContactSHA256']=='82659ba18898389f35234865cc230c4eb2b1913b6124bf9299091ce914454b1e'
mfile=R/'models/TankApexA/TankApexA_ARTIST_MANIFEST.json';m=json.loads(mfile.read_text());proof=mfile.with_name('TankApexA_FRESH_REIMPORT_GEOMETRY_PROOF.json');p=json.loads(proof.read_text());receipt=R/'APEX_SEMICIRCULAR_FINAL_ACTUAL_VISUAL_RECEIPT.json';r=json.loads(receipt.read_text())
assert sha(mfile)==r['ExactCurrentArtistManifestSHA256']==p['ManifestSHA256']
assert sha(proof)==r['ExactActualGeometryProofSHA256']
assert r['SourceOnly'] and not r['NativeStudioVerified']
fit=A/'aquarium_planning/multifish_independent_qa/APEX_FINAL_OLD_AND_EXPANDED_MIREMAW_CONTINUOUS_FIT.json';audit=fit.with_name('APEX_FINAL_RAW_79_IDS_WATER_ARCH_VIEW_AUDIT.json');assert sha(fit)==r['ExactIndependentFullExpanded24StudBossContinuousFitSHA256'] and json.loads(audit.read_text())['ManifestSHA256']==sha(mfile)
assert m['ProposedExpandedWetSize']==[20,11,28.8] and len(m['IndependentPieceIds'])==79
for x in r['Files']:
 f=R/x['File'];assert sha(f)==x['SHA256'] and f.stat().st_size==x['Bytes']
images={}
for row in r['Rows']:
 raw=R/row['ActualRawPNG'];den=R/row['DenoisedPNG'];meta=raw.with_suffix('.json');d=json.loads(meta.read_text())
 assert sha(raw)==row['ActualRawPNGSHA256']==d['ActualRenderSHA256'] and sha(meta)==row['ActualRenderMetadataSHA256'] and sha(den)==row['DenoisedPNGSHA256'] and row['NonGenerativeNoiseFilteringOnly']
 assert d['TankGLBSHA256']==row['ActualTankSourceGLBSHA256']==m['Near']['AssembledProofOnly']['SHA256'] and d['SourceOnly'] and not d['NativeStudioVerified']
 images[row['View']]=Image.open(den).convert('RGB')
assert set(images)=={'FullReservoir','SemicircularApproach'}
original=Image.open(prior).convert('RGB');sheet=original.copy();assert sheet.size==(2420,2370)
# Exact same first nine cards/title, actual new two views only.
W,H=sheet.size;y=1648;bg=(9,23,34);fg=(244,240,227);muted=(155,192,194)
B='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf';F='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';label=ImageFont.truetype(B,31);small=ImageFont.truetype(F,23);d=ImageDraw.Draw(sheet)
d.rectangle((0,y,W,H),fill=bg);d.rounded_rectangle((29,y,2390,2341),radius=15,outline=(61,95,104),width=2,fill=(12,31,43));d.text((48,y+11),'Apex • expanded semicircular walk-through',font=label,fill=fg);d.text((48,y+49),'79 paid parts • 20 × 11 × 28.8 stud upper swim volume • 9.84 stud clear arch span • actual source previews',font=small,fill=muted)
for i,kind in enumerate(('FullReservoir','SemicircularApproach')):
 im=images[kind];x=55+i*1180;scale=min(1110/im.width,548/im.height);im=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.LANCZOS);sheet.paste(im,(x+(1110-im.width)//2,y+81));d.text((x+10,y+641),'Actual enlarged reservoir • 24-stud fish pose'if i==0 else'Actual broad dry glass arch',font=label,fill=fg)
assert ImageChops.difference(original.crop((0,0,W,y)),sheet.crop((0,0,W,y))).getbbox() is None
out=R/'preview/Ten_Seamless_Aquarium_Exhibits_Expanded_Apex_Actual_Contact.png';sheet.save(out)
oldrows=old['ModelRows'];ordinary=[q for q in oldrows if q['TankId']!='TankApexA'];ids=m['IndependentPieceIds'];assert len(ordinary)==9
apexrow={'TankId':'TankApexA','PaidPieceCount':len(ids),'PieceIds':ids,'ActualFreshRawGLBs':160,'NearTriangles':m['Near']['Triangles'],'LOD1Triangles':m['LOD1']['Triangles'],'MaxIndividualTriangles':max(m['Near']['MaxLeafTriangles'],m['LOD1']['MaxLeafTriangles'])}
rows=ordinary+[apexrow];allids=[x for q in rows for x in q['PieceIds']];assert len(allids)==len(set(allids))==350
meta=out.with_suffix('.json');data={**old,'ContactSHA256':sha(out),'PriorNineContactSourceSHA256':sha(prior),'PriorNineContactMetadataSHA256':sha(pm),'ExactPriorNinePixelsPreserved':[0,0,W,y],'OnlyApexCardUpdated':True,'ModelRows':rows,'TankRows':[q for q in old['TankRows'] if q['TankId']!='TankApexA']+[{'TankId':'TankApexA','ActualSourceGLBSHA256':m['Near']['AssembledProofOnly']['SHA256'],'ActualProofSHA256':sha(proof),'ActualIndependentRawViewFitSHA256':sha(audit),'ActualIndependentExpandedWeightedFitSHA256':sha(fit),'ActualApexVisualReceiptSHA256':sha(receipt),'ActualCurrentSourceRenderViews':r['Rows']}],'ActualNearTotalTriangles':sum(q['NearTriangles']for q in rows),'ActualLOD1TotalTriangles':sum(q['LOD1Triangles']for q in rows),'MaximumIndividualTriangles':max(q['MaxIndividualTriangles']for q in rows),'ActualNewApexPhysicalWetXYZ':m['ProposedExpandedWetSize'],'OldNativeMarkerUnchanged':True}
assert len(data['TankRows'])==10 and len(rows)==10 and sum(q['ActualFreshRawGLBs']for q in rows)==720
meta.write_text(json.dumps(data,indent=2)+'\n')
whitelist=R/'UPDATED_TEN_CONTACT_TRANSFER_ALLOWLIST.json'
files=[Path(__file__).resolve(),out,meta]
whitelist.write_text(json.dumps({'SourceOnly':True,'NoLiveActivation':True,'ExactFileCount':len(files),'ExactBytes':sum(q.stat().st_size for q in files),'ActualVisualReceiptSHA256':sha(receipt),'ExactPriorNinePixelsPreserved':True,'Files':[{'File':str(q.relative_to(R)),'SHA256':sha(q),'Bytes':q.stat().st_size}for q in files]},indent=2)+'\n')
print('UPDATED TEN CONTACT',sha(out),sha(meta),sha(whitelist),data['ActualNearTotalTriangles'],data['ActualLOD1TotalTriangles'])
