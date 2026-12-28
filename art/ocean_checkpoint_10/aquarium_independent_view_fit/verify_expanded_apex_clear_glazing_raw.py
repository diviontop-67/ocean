"""Independent native-coordinate raw GLB audit; reads all actual independent
tank part assets, exact artist manifests and canonical proposed wet plan.
No Blender, no native activation. Glass opacity and physical face samples."""
from pathlib import Path
import hashlib,json,struct,math
import numpy as np
P=Path(__file__).resolve().parent;A=P.parent;R=A/'aquarium_exhibits_modern';LAY=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';layout=json.loads(LAY.read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();counts=0;issues=[]
def ck(v,msg):
 global counts;counts+=1
 if not v:raise AssertionError(msg)
def matrix(n):
 if 'matrix' in n:return np.array(n['matrix'],float).reshape(4,4).T
 x,y,z,w=n.get('rotation',[0,0,0,1]);r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
 M=np.eye(4);M[:3,:3]=r@np.diag(n.get('scale',[1,1,1]));M[:3,3]=n.get('translation',[0,0,0]);return M
def parse(f):
 r=f.read_bytes();head,ver,length=struct.unpack_from('<4sII',r);ck(head==b'glTF'and ver==2 and length==len(r),(f,'raw header'));n,t=struct.unpack_from('<I4s',r,12);j=json.loads(r[20:20+n]);off=20+n;ln,typ=struct.unpack_from('<I4s',r,off);ck(typ==b'BIN\0',(f,'raw embedded binary'));buf=r[off+8:off+8+ln]
 def get(i):
  a=j['accessors'][i];b=j['bufferViews'][a['bufferView']];dt={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']];n={'SCALAR':1,'VEC3':3,'VEC2':2,'VEC4':4}[a['type']];offset=b.get('byteOffset',0)+a.get('byteOffset',0);item=np.dtype(dt).itemsize;stride=b.get('byteStride',n*item);return np.ndarray((a['count'],n),dtype=dt,buffer=buf,offset=offset,strides=(stride,item)).copy()
 rows=[]
 def visit(i,world):
  n=j['nodes'][i];m=world@matrix(n)
  if 'mesh' in n:
   per=0
   for p in j['meshes'][n['mesh']]['primitives']:
    q=get(p['attributes']['POSITION']).astype(float);q=q@m[:3,:3].T+m[:3,3];ix=get(p['indices']).reshape(-1).astype(int)if 'indices'in p else np.arange(len(q));ck(np.all((ix>=0)&(ix<len(q))) and len(ix)%3==0 and p.get('mode',4)==4,(f,'actual triangles'));tri=q[ix.reshape(-1,3)];mat=j['materials'][p['material']];mode=mat.get('alphaMode','OPAQUE');alpha=float(mat.get('pbrMetallicRoughness',{}).get('baseColorFactor',[1,1,1,1])[3]);rows.append((tri,mat['name'],mode,alpha,mat.get('alphaCutoff',.5),n['name']));per+=len(tri)
   ck(0<per<20000,(f,'actual per mesh under20k',per))
  for k in n.get('children',[]):visit(k,m)
 for i in j['scenes'][j.get('scene',0)]['nodes']:visit(i,np.eye(4))
 return rows
def ray(tri,o,d,maxdist):
 o=np.array(o,dtype=float);d=np.array(d,dtype=float);e1=tri[:,1]-tri[:,0];e2=tri[:,2]-tri[:,0];p=np.cross(np.broadcast_to(d,e2.shape),e2);det=np.einsum('ij,ij->i',e1,p);ok=np.abs(det)>1e-9
 T=np.zeros(len(det));T[ok]=1/det[ok];v=o-tri[:,0];u=np.einsum('ij,ij->i',v,p)*T;Q=np.cross(v,e1);w=Q@d*T;dist=np.einsum('ij,ij->i',e2,Q)*T;mask=ok&(u>=-1e-6)&(w>=-1e-6)&(u+w<=1+1e-6)&(dist>1e-5)&(dist<maxdist-1e-5);return np.flatnonzero(mask)
def unique_hit_count(tri,hit,o,d):
 if not len(hit):return 0
 # coplanar adjacent triangles sharing a seam count once.
 return len(np.unique(np.round((tri[hit].mean(axis=1)-np.array(o))@np.array(d),4)))
fs=[R/'starter_a_clear_view_revision/STARTERA_ARTIST_MANIFEST.json']+sorted((R/'modular_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'))+sorted((R/'late_gallery_clear_view_revision/models').glob('*/*_ARTIST_MANIFEST.json'));fs=[f for f in fs if f.parent.name!='TankApexA']+[R/'apex_semicircular_expansion/models/TankApexA/TankApexA_ARTIST_MANIFEST.json'];ck(len(fs)==10,'all exactly 10 source tank IDs')
results=[];structuralIssues=[];naturalDecorOcclusions=[];actualSupportMidTri=0;maxClampPenetrationFraction=0
for f in fs:
 d=json.loads(f.read_text());id=d['TankId'];root=f.parent if id=='TankStarterA'else f.parents[2];p=layout['TankPlans'][id];ck(d['TankOriginPlotXYZ'][0]==p['Center'][0]and d['TankOriginPlotXYZ'][2]==p['Center'][1]and d['TankYaw']==p['Yaw'],(id,'exact old placement unchanged'));ck((d.get('ExactArchitectLayoutSHA256')or d.get('ExactPlanSHA256'))==sha(LAY),(id,'exact plan bytes'))
 if id=='TankStarterA':
  c=np.array(d['CertifiedWetBoxRoblox']['Center']);h=np.array(d['CertifiedWetBoxRoblox']['Size'])/2;lo=c-h;hi=c+h
 else:
  a=np.array(d['WetBoundsBlenderLo']);b=np.array(d['WetBoundsBlenderHi']);lo=np.array([a[0],a[2],-b[1]]);hi=np.array([b[0],b[2],-a[1]])
 ck(sorted(np.round((hi-lo)[[0,2]],5).tolist())==sorted(p['WetXZ']),(id,'old wet envelope',lo,hi,p))
 if id=='TankApexA':ck([lo[1],hi[1]]==p['WetLocalY'] and d['TrueDryArchClearHeight']==p['DryClearHeight'] and d['TrueDryArchClearWidth']==p['DryPortalWidth'],(id,'old actual dry/wet dimensions unchanged'))
 row={'TankId':id,'ManifestSHA256':sha(f),'ExactLayoutSHA256':sha(LAY),'ExactOldWetBoxRawRuntimeXYZ':[lo.tolist(),hi.tolist()],'ActualBothTiers':[]}
 for tier in ('Near','LOD1'):
  tri=[];ids=[];modes=[];alphas=[];materials=[];bounds=[];encoded=[];glassParts=0;files=d[tier]['Pieces'];required=d['PrivateFunctionalWetRequiredPieceIds'];ck(set(required).issubset(files),(id,'same required parts in each edition'))
  for key,r in files.items():
   path=root/r['File'];ck(path.is_file()and sha(path)==r['SHA256']and path.stat().st_size==r['Bytes'],(id,tier,key,'exact raw source bytes'));rs=parse(path);actual_count=sum(len(t)for t,_,_,_,_,_ in rs);ck(actual_count==r['Triangles'],(id,tier,key,'exact raw tris'));isglass=('Glass' in key or key.endswith('ElevatedClearWetDeck'))and 'GlassSupportDeckTrim'not in key
   if isglass:
    glassParts+=1
    expected=float(d['ClearElevatedDeckAlpha']if key.endswith('ElevatedClearWetDeck')else d['ClearGlassAlpha']);ck(any(m=='BLEND'and abs(a-expected)<1e-6 for _,n,m,a,_,_ in rs),(id,tier,key,'actual transparent surface encoding'));ck(all((m=='BLEND'and a<=.03)or(m=='MASK' and a==0 and cutoff>=.49)for _,n,m,a,cutoff,_ in rs),(id,tier,key,'no hidden opaque pane primitives',[(n,m,a)for _,n,m,a,_,_ in rs]));encoded += [(key,n,m,a)for _,n,m,a,_,_ in rs]
   for t,n,m,a,cutoff,_ in rs:
    tri.append(t);ids.extend([key]*len(t));modes.extend([m]*len(t));alphas.extend([a]*len(t));materials.extend([n]*len(t))
  t=np.concatenate(tri);ids=np.array(ids);modes=np.array(modes);alphas=np.array(alphas);materials=np.array(materials);bounds=[t.min(axis=(0,1)),t.max(axis=(0,1))];opaque=(modes=='OPAQUE')|((modes=='MASK')&(alphas>=.49))|((modes=='BLEND')&(alphas>=.70));glass=np.array(['Glass' in a or a.endswith('ElevatedClearWetDeck')for a in ids])&(modes=='BLEND')
  raytests=0;blocked=[];passcount=0;panehits=0
  # Exact public eye-side direction from canonical layout Inspect point,
  # converted to model local for actual tank rotation, and four cardinal
  # inner wet visibility fans for broad unobstructed viewing.
  if id!='TankApexA':
   half=(hi-lo)/2;ct=(hi+lo)/2
   for axis in (0,2):
    aside=2 if axis==0 else 0
    for s in(-1,1):
     dd=np.zeros(3);dd[axis]=-s
     for uf in(-.55,-.28,0,.28,.55):
      for yf in(.20,.35,.50,.65,.80):
       target=ct.copy();target[aside]=ct[aside]+half[aside]*uf;target[1]=lo[1]+(hi[1]-lo[1])*yf;origin=target.copy();origin[axis]=bounds[1][axis]+2 if s>0 else bounds[0][axis]-2;dist=abs(origin[axis]-target[axis]);hit=ray(t,origin,dd,dist);bad=hit[opaque[hit]];g=hit[glass[hit]];raytests+=1
       if len(bad) or not len(g):blocked.append({'Axis':axis,'Side':s,'EyeSideOffset':uf,'HeightFraction':yf,'ActualOpaquePieces':sorted(set(ids[bad].tolist())),'ActualBlendPaneHitCount':len(g)})
       else:passcount+=1;panehits+=len(g)
  else:
   # Actual dry visitor under arch, upward into unchanged elevated wet
   # adult boss volume. Broad off-seam samples and all seam midpoints.
   for zz in(-12,-8,-4,0,4,8,12):
    for xx in(-1.8,-.9,0,.9,1.8):
     origin=[xx,4.65,zz];target=[xx,11.8,zz];dd=[0,1,0];hit=ray(t,origin,dd,target[1]-origin[1]);bad=hit[opaque[hit]];g=hit[glass[hit]];raytests+=1
     if len(bad)or not len(g):blocked.append({'DryTunnelX':xx,'DryTunnelZ':zz,'ActualOpaquePieces':sorted(set(ids[bad].tolist())),'ActualBlendPaneHitCount':len(g)})
     else:passcount+=1;panehits+=len(g)
  # Independently check actual source Inspect direction, not a hypothetical
  # opposite side. Every eye is in the exact authoritative proposed aisle.
  actualEyeCases=0;actualEyePass=0
  if id!='TankApexA':
   b=np.array(p['Inspect'])-np.array(p['Center']);theta=math.radians(d['TankYaw']);local=np.array([math.cos(theta)*b[0]-math.sin(theta)*b[1],math.sin(theta)*b[0]+math.cos(theta)*b[1]])
   eye=np.array([local[0],4.65-d['TankOriginPlotXYZ'][1],local[1]]);u=local/np.linalg.norm(local);tangent=np.array([-u[1],u[0]]);half=(hi-lo)/2;ct=(hi+lo)/2
   extent=min(half[0]/max(.0001,abs(tangent[0])),half[2]/max(.0001,abs(tangent[1])))
   for off in(-.52,-.26,0,.26,.52):
    for yf in(.25,.5,.75):
     target=ct.copy();target[[0,2]]+=tangent*extent*off;target[1]=lo[1]+(hi[1]-lo[1])*yf;delta=target-eye;dist=np.linalg.norm(delta);hit=ray(t,eye,delta/dist,dist);bad=hit[opaque[hit]];g=hit[glass[hit]];actualEyeCases+=1
     if len(g) and not len(bad):actualEyePass+=1
     else:blocked.append({'ActualCanonicalInspectRay':True,'ActualInspectOffset':off,'HeightFraction':yf,'ActualOpaquePieces':sorted(set(ids[bad].tolist())),'ActualBlendPaneHitCount':len(g)})
   # Exact every opaque structural support triangle; no actual vertical
   # mullion face persists across the middle portion of the certified wet
   # prism. Opaque base/crown clamps are real and remain at ends.
   supporting=np.array([(':Mullion:' in a or ':Support:' in a)for a in ids])&opaque
   bound=(hi[1]-lo[1])*.15;mid=supporting&(t[:,:,1].max(axis=1)>lo[1]+bound)&(t[:,:,1].min(axis=1)<hi[1]-bound);sup=t[supporting];maxClampPenetrationFraction=max(maxClampPenetrationFraction,float(np.max(np.minimum(sup[:,:,1].max(axis=1)-lo[1],hi[1]-sup[:,:,1].min(axis=1))/(hi[1]-lo[1])))) if len(sup)else maxClampPenetrationFraction
   actualSupportMidTri+=int(mid.sum());ck(not mid.any(),(id,tier,'opaque support actual triangles in central wet viewing band',sorted(set(ids[mid].tolist()))))
  if blocked:
   natural=[];hard=[]
   for v in blocked:
    if v['ActualBlendPaneHitCount']>0 and v['ActualOpaquePieces'] and all(('HabitatPlant' in a or 'HabitatRock' in a or 'HabitatStone' in a)for a in v['ActualOpaquePieces']):natural.append(v)
    else:hard.append(v)
   if natural:naturalDecorOcclusions.append({'TankId':id,'Tier':tier,'IntentionalActualHabitatOcclusionSamples':natural})
   if hard:structuralIssues.append({'TankId':id,'Tier':tier,'ActualStructuralOrMissingPaneSightSamples':hard})
  row['ActualBothTiers'].append({'Tier':tier,'ActualIndividualRawPartCount':len(files),'ActualRawTriangles':len(t),'TransparentIndependentActualPaneParts':glassParts,'ActualGLTFPaneMaterialModes':list(sorted(set((m,round(a,5))for _,n,m,a in encoded))),'ActualRawLocalBoundsXYZ':[z.tolist()for z in bounds],'ActualOpaqueFreeSightRays':passcount,'ActualCanonicalPublicInspectRays':actualEyeCases,'ActualCanonicalPublicInspectCompletelyUnobstructedRays':actualEyePass,'ActualActualSightRays':raytests,'ActualBlendPaneTriangleHits':panehits,'BlockedOrMissingPaneSightSamples':blocked})
 results.append(row);print('RAW_EXHIBIT_VIEW',id,[(v['Tier'],v['ActualOpaqueFreeSightRays'],v['ActualActualSightRays'])for v in row['ActualBothTiers']],flush=True)
out={'Schema':'IndependentTenTankExactRawGLTFViewFitV1','ExactPlanSHA256':sha(LAY),'ActualChecks':counts,'ExactTenTankIds':len(results),'ActualTwoTierIndependentPartFiles':sum(v['ActualIndividualRawPartCount']for r in results for v in r['ActualBothTiers']),'ActualTotalSightRays':sum(v['ActualActualSightRays']for r in results for v in r['ActualBothTiers']),'ActualOpaqueFreeSightRays':sum(v['ActualOpaqueFreeSightRays']for r in results for v in r['ActualBothTiers']),'NoNativeStudioClaim':True,'SourceReviewOnly':True,'ActualTankRows':results,'NoOpaqueStructuralMullionTriangleInCentral70PercentViewingBand':actualSupportMidTri==0,'MaximumActualPerimeterClampWetHeightPenetrationFraction':maxClampPenetrationFraction,'ActualStructurallyBlockedOrMissingPaneSightSamples':structuralIssues,'ActualNaturallyOccludedByRealHabitatDecor':naturalDecorOcclusions,'ActualCanonicalPublicInspectRays':sum(v['ActualCanonicalPublicInspectRays']for r in results for v in r['ActualBothTiers'])};(P/'ACTUAL_EXPANDED_APEX_INDEPENDENT_TEN_TANK_RAW_VIEW_FIT.json').write_text(json.dumps(out,indent=2)+'\n');print('INDEPENDENT_CLEAR_RAW_GLASS',counts,len(results),out['ActualTwoTierIndependentPartFiles'],out['ActualOpaqueFreeSightRays'],out['ActualTotalSightRays'],'STRUCTURAL_ISSUE_TIERS',len(structuralIssues),'NATURAL_DECOR_TIERS',len(naturalDecorOcclusions))
