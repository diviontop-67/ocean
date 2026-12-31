#!/usr/bin/env python3
"""Original purely cosmetic slow marine motion. Never reads gameplay/engine code.
Append-only GLTF motion extension to the exact user-approved static visual model.
All original BIN/accessors/hierarchy/materials/prior animation arrays stay identical.
"""
from pathlib import Path
import json, hashlib, struct, math, copy, base64
import numpy as np
from scipy.spatial.transform import Rotation as Rotation
from PIL import Image, ImageDraw
P=Path(__file__).resolve().parent; SRC=P.parent/'miremaw_visual_redesign'/'raw'
H=lambda x:hashlib.sha256(x).hexdigest()
EXPECTED={'Near':'7238c7b67552132870b5941f0985d4cb4d6c2932d4ae86c2afd556a653596d27','LOD1':None,'LOD2':None}
for t in ('LOD1','LOD2'):
 r=json.loads((P.parent/'miremaw_visual_redesign/reports/MIREMAW_ACTUAL_SOURCE_GENERATION.json').read_text())
 EXPECTED[t]=next(x['RawSHA256'] for x in r['Rows'] if x['Tier']==t)
DT={5121:'<u1',5123:'<u2',5125:'<u4',5126:'<f4'}; NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def read_bytes(b):
 assert b[:4]==b'glTF' and struct.unpack_from('<I',b,8)[0]==len(b)
 l,k=struct.unpack_from('<II',b,12); assert k==0x4e4f534a
 j=json.loads(b[20:20+l]); n,k=struct.unpack_from('<II',b,20+l);assert k==0x004e4942
 d=b[28+l:28+l+n];assert len(d)==n
 return j,d[:j['buffers'][0]['byteLength']]
def get(j,d,i):
 a=j['accessors'][i];s=j['bufferViews'][a['bufferView']];dt=np.dtype(DT[a['componentType']]);n=NC[a['type']];assert s.get('byteStride',n*dt.itemsize)==n*dt.itemsize
 return np.frombuffer(d,dtype=dt,count=a['count']*n,offset=s.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n).copy()
def encode(j,d):
 js=json.dumps(j,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode();js+=b' '*((-len(js))%4);d+=b'\0'*((-len(d))%4)
 return struct.pack('<4sII',b'glTF',2,28+len(js)+len(d))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(d),0x004e4942)+d

def rest(n,p): return np.asarray(n.get(p,{'rotation':[0,0,0,1],'scale':[1,1,1],'translation':[0,0,0]}[p]),float)
def qcanon(a):
 a=np.asarray(a,float);a/=np.linalg.norm(a,axis=-1,keepdims=True)
 for i in range(1,len(a)):
  if np.dot(a[i-1],a[i])<0:a[i]*=-1
 return a

def hierarchy(j, rot=None, trs=None):
 parents={ch:i for i,n in enumerate(j['nodes']) for ch in n.get('children',[])};cache={}
 def world(i):
  if i in cache:return cache[i]
  nd=j['nodes'][i];q=rest(nd,'rotation') if rot is None or i not in rot else rot[i];t=rest(nd,'translation') if trs is None or (i,'translation') not in trs else trs[i,'translation'];s=rest(nd,'scale') if trs is None or (i,'scale') not in trs else trs[i,'scale']
  m=np.eye(4);m[:3,:3]=Rotation.from_quat(q).as_matrix()*s[None,:];m[:3,3]=t
  cache[i]=world(parents[i])@m if i in parents else m;return cache[i]
 for i in range(len(j['nodes'])):world(i)
 return cache

# Physical motion: stable weighted anterior, progressively delayed lateral wave
# along the rear flexible chain, subtle pitch plus counterbalanced fin strokes.
# The terminal caudal fan has deliberately low independent flex; the peduncle supplies its broad stroke without stretching skin around the distal fan.
# No center translation or runtime bindings.
CLIPS={
 'Creature_Miremaw_A_VisualIdleHover':{'Duration':4.8,'Amplitude':[.22,.62,1.25,2.0,2.8,3.65,1.18],'Phase':[.0,.34,.71,1.12,1.52,1.89,2.22],'HeadYaw':.38,'HeadPitch':.35,'Fin':1.9,'TailPitch':.65,'Jaw':.35,'Lure':.7},
 'Creature_Miremaw_A_VisualSlowGlide':{'Duration':3.6,'Amplitude':[.4,2.55,4.6,6.6,8.7,11.2,3.1],'Phase':[.0,.36,.73,1.13,1.55,1.94,2.31],'HeadYaw':.55,'HeadPitch':.47,'Fin':4.0,'TailPitch':1.25,'Jaw':.25,'Lure':1.3}}
CHAIN=['Spine_01','Spine_02','Spine_03','Spine_04','Tail_01','Tail_02','Tail_03']
RATE=20

def motion_func(j,name,ts):
 c=CLIPS[name];ts=np.asarray(ts,float);phase=2*np.pi*ts/c['Duration']; wr=hierarchy(j);out={}
 for idx in j['skins'][0]['joints']:
  n=j['nodes'][idx];b=n['name'];q0=Rotation.from_quat(rest(n,'rotation'))
  z=np.zeros(len(ts));v=np.zeros((len(ts),3))
  if b in CHAIN:
   k=CHAIN.index(b);a=c['Amplitude'][k];p=c['Phase'][k]
   # Root bone's local Z is global up, so bend about Z for fish-like lateral waves.
   v[:,2]=a*(.91*np.sin(phase-p)+.09*np.sin(2*phase-p-.32))
   v[:,0]=c['TailPitch']*(k/6)**1.9*np.sin(phase-p+.42)*(0.46 if k==6 else 1.0)
  elif b=='Head':
   v[:,2]=-c['HeadYaw']*np.sin(phase-.02);v[:,0]=c['HeadPitch']*np.sin(phase+.41);v[:,1]=.20*np.sin(phase-.45)
  elif b.startswith('Pectoral_') or b.startswith('Pelvic_'):
   sg=1 if b.endswith('_L') else -1; rear=b.startswith('Pelvic_');amp=c['Fin']*(.52 if rear else 1.)
   # Hinge visual about longitudinal world X; inverse rest bone frame converts it.
   g=wr[idx][:3,:3];axis=np.linalg.solve(g,np.array([1.,0.,0.]));axis/=np.linalg.norm(axis)
   twist=np.linalg.solve(g,np.array([0.,1.,0.]));twist/=np.linalg.norm(twist)
   lag=.53 if rear else .18; ang=sg*amp*(.77*np.sin(phase-lag+sg*.18)+.23*np.sin(2*phase-.75+sg*.1))
   v=ang[:,None]*axis+.20*amp*np.sin(phase-lag-1.0)[:,None]*twist
  elif b in ('Dorsal','Anal'):
   g=wr[idx][:3,:3];axis=np.linalg.solve(g,np.array([1.,0.,0.]));axis/=np.linalg.norm(axis)
   v=(.30*c['Fin']*np.sin(phase-(.84 if b=='Dorsal' else 1.11)))[:,None]*axis
  elif b=='Jaw':
   # Low-amplitude, evenly breathing at rest, not a bite/opening action.
   g=wr[idx][:3,:3];axis=np.linalg.solve(g,np.array([0.,0.,1.]));axis/=np.linalg.norm(axis)
   v=(c['Jaw']*.5*(1-np.cos(phase+.71)))[:,None]*axis
  elif b=='Lure':
   g=wr[idx][:3,:3];axis=np.linalg.solve(g,np.array([0.,1.,0.]));axis/=np.linalg.norm(axis)
   v=(c['Lure']*np.sin(phase-1.3))[:,None]*axis
  out[idx]=qcanon((q0*Rotation.from_rotvec(np.deg2rad(v))).as_quat())
 return out

def seam_adj(q):
 q=q.copy(); a=Rotation.from_quat(q[0]);r=(a.inv()*Rotation.from_quat(q[1])).as_rotvec();l=(a.inv()*Rotation.from_quat(q[-2])).as_rotvec();v=(r-l)*.5
 q[1]=(a*Rotation.from_rotvec(v)).as_quat();q[-2]=(a*Rotation.from_rotvec(-v)).as_quat();q[-1]=q[0]
 return qcanon(q)

def author(j,d):
 j=copy.deepcopy(j);d=bytearray(d);v0=len(j['bufferViews']);a0=len(j['accessors']); an0=len(j['animations']); b0=len(d);idxcache={}
 def acc(v,ty,bounds=False):
  v=np.ascontiguousarray(v,dtype='<f4').reshape(-1,NC[ty]);key=(ty,v.tobytes(),bounds)
  if key in idxcache:return idxcache[key]
  d.extend(b'\0'*((-len(d))%4));start=len(d);r=v.tobytes();d.extend(r)
  vi=len(j['bufferViews']);j['bufferViews'].append({'buffer':0,'byteOffset':start,'byteLength':len(r)})
  a={'bufferView':vi,'componentType':5126,'count':len(v),'type':ty}
  if bounds:a.update(min=v.min(0).tolist(),max=v.max(0).tolist())
  i=len(j['accessors']);j['accessors'].append(a);idxcache[key]=i;return i
 for name,c in CLIPS.items():
  T=c['Duration'];ts=np.linspace(0,T,round(T*RATE)+1);tc=np.array([0.,T]);q=motion_func(j,name,ts)
  act={'name':name,'samplers':[],'channels':[]};smcache={}
  for i in j['skins'][0]['joints']:
   for path in ('translation','rotation','scale'):
    if path=='rotation':
     vv=seam_adj(q[i]);constant=np.max(np.abs(vv-vv[0]))<1e-8
     if constant:vv=vv[[0,-1]]
    else:constant=True;vv=np.stack([rest(j['nodes'][i],path)]*2)
    ti=acc(tc if constant else ts,'SCALAR',True);oi=acc(vv,'VEC4' if path=='rotation' else 'VEC3');key=(ti,oi)
    if key not in smcache:
     smcache[key]=len(act['samplers']);act['samplers'].append({'input':ti,'output':oi,'interpolation':'LINEAR'})
    act['channels'].append({'sampler':smcache[key],'target':{'node':i,'path':path}})
  j['animations'].append(act)
 j['buffers'][0]['byteLength']=len(d)
 # Exact deterministic append patch, no old source data duplicated.
 return j,bytes(d),{'BaseCounts':{'BufferViews':v0,'Accessors':a0,'Animations':an0,'BINBytes':b0},'AppendBufferViews':j['bufferViews'][v0:],'AppendAccessors':j['accessors'][a0:],'AppendAnimations':j['animations'][an0:],'AppendBINBase64':base64.b64encode(d[b0:]).decode()}

def slerp(a,b,u):
 a=np.asarray(a,float);b=np.asarray(b,float);dot=np.dot(a,b)
 if dot<0:b=-b;dot=-dot
 dot=np.clip(dot,-1,1)
 if dot>.9995:q=(1-u)*a+u*b;return q/np.linalg.norm(q)
 th=np.arccos(dot);return (np.sin((1-u)*th)*a+np.sin(u*th)*b)/np.sin(th)

def decode_clip(j,d,name):
 a=next(x for x in j['animations'] if x['name']==name);cur={}
 for c in a['channels']:
  s=a['samplers'][c['sampler']];cur[c['target']['node'],c['target']['path']]=(get(j,d,s['input']).ravel().astype(float),get(j,d,s['output']).astype(float))
 return cur

def eval_curve(c,t):
 q={};tr={}
 for (i,p),(ts,v) in c.items():
  k=max(0,min(len(ts)-2,np.searchsorted(ts,t,side='right')-1));u=np.clip((t-ts[k])/(ts[k+1]-ts[k]),0,1)
  if p=='rotation':q[i]=slerp(v[k],v[k+1],u)
  else:tr[i,p]=(1-u)*v[k]+u*v[k+1]
 return q,tr

def setup_deform(j,d):
 ib=get(j,d,j['skins'][0]['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1);jj=j['skins'][0]['joints'];parts=[]
 for m in j['meshes']:
  a=m['primitives'][0];v=get(j,d,a['attributes']['POSITION']).astype(float);w=get(j,d,a['attributes']['WEIGHTS_0']).astype(float);i=get(j,d,a['attributes']['JOINTS_0']).astype(int);f=get(j,d,a['indices']).reshape(-1,3).astype(int);assert np.max(abs(w.sum(1)-1))<1e-6
  hv=np.c_[v,np.ones(len(v))];parts.append((v,hv,w,i,f))
 def deform(q=None,tr=None):
  worlds=hierarchy(j,q,tr);bm=np.stack([worlds[k] for k in jj])@ib;vs=[]
  for v,hv,w,i,f in parts:
   out=np.zeros_like(v)
   for k in range(4):
    good=w[:,k]>1e-9
    if np.any(good):out[good]+=np.einsum('nij,nj->ni',bm[i[good,k],:3,:],hv[good])*w[good,k,None]
   vs.append(out)
  return vs
 return parts,deform

def area(v,f):
 return np.linalg.norm(np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]),axis=1)*.5

def combined(parts,verts):
 out=[];off=0
 for p,v in zip(parts,verts):out.append(p[4]+off);off+=len(v)
 return np.concatenate(verts),np.concatenate(out)

def mask(v,f,eye,sz):
 F=np.array(eye,float);F/=np.linalg.norm(F);r=np.cross(F,[0,1,0]);r/=np.linalg.norm(r);u=np.cross(r,F);xy=np.stack([v@r,v@u],axis=1);S=sz*2;p=xy*(sz/62)+[S/2,S/2];p[:,1]=S-p[:,1];im=Image.new('1',(S,S));d=ImageDraw.Draw(im)
 for t in f:d.polygon([tuple(p[i]) for i in t],fill=1)
 return np.asarray(im)

def proof_tier(t,old_b,j0,d0,new_b,j,d):
 assert d[:len(d0)]==d0
 assert j['nodes']==j0['nodes'] and j['skins']==j0['skins'] and j['meshes']==j0['meshes']
 n=len(j0['animations']);assert j['animations'][:n]==j0['animations'];assert j['accessors'][:len(j0['accessors'])]==j0['accessors'];assert j['bufferViews'][:len(j0['bufferViews'])]==j0['bufferViews']
 tmp=copy.deepcopy(j);tmp['animations']=tmp['animations'][:n];tmp['accessors']=tmp['accessors'][:len(j0['accessors'])];tmp['bufferViews']=tmp['bufferViews'][:len(j0['bufferViews'])];tmp['buffers'][0]['byteLength']=len(d0);assert tmp==j0
 parts,defm=setup_deform(j,d);R=defm();rest_error=max(float(np.max(np.linalg.norm(v-p[0],axis=1))) for p,v in zip(parts,R));assert rest_error<.0001
 rest_area=[area(v,p[4]) for p,v in zip(parts,R)];row={'Tier':t,'SourceSHA256':H(old_b),'DerivativeSHA256':H(new_b),'OriginalBINBytesExact':len(d0),'AllHistoricalVisualAnimationsByteExact':True,'AllOriginalNonAppendJSONExact':True,'RigJointCount':len(j['skins'][0]['joints']),'MaxSkinInfluence':max(int(np.count_nonzero(p[2]>1e-8,axis=1).max()) for p in parts),'RestVertexMaxErrorStud':rest_error,'Triangles':sum(len(p[4]) for p in parts),'AddedBytes':len(new_b)-len(old_b),'Clips':[]}
 poses={}
 for name,c in CLIPS.items():
  T=c['Duration'];cur=decode_clip(j,d,name);assert set(cur)=={(i,p) for i in j['skins'][0]['joints'] for p in ('translation','rotation','scale')}
  qc=[];speed=[];step=[];seam=0.;seamv=0.;const=0
  for (i,p),(ts,v) in cur.items():
   assert ts[0]==0 and abs(ts[-1]-T)<1e-6 and np.all(np.diff(ts)>0)
   if p=='rotation':
    assert abs(np.linalg.norm(v,axis=1)-1).max()<1e-6
    r=Rotation.from_quat(v);a=(r[:-1].inv()*r[1:]).as_rotvec();w=a/np.diff(ts)[:,None];seam=max(seam,float(np.rad2deg((r[0].inv()*r[-1]).magnitude())));seamv=max(seamv,float(np.rad2deg(np.linalg.norm(w[0]-w[-1]))));step.append(float(np.rad2deg(np.linalg.norm(a,axis=1).max())));speed.append(float(np.rad2deg(np.linalg.norm(w,axis=1).max())))
   else:assert np.max(np.abs(v-rest(j['nodes'][i],p)))<5e-7
   if len(ts)==2:const+=1
  assert seam<1e-5 and seamv<.002 and max(step)<4
  sampled=np.linspace(0,T,round(T*RATE)*2+1);first=None;maxstep=0.;maxdisp=0.;ratio_min=1.;ratio_max=1.;bad=0;prev=None;err=0.;ss=[];tail=[];maxedge=0.
  analytic=motion_func(j,name,sampled)
  for ii,tt in enumerate(sampled):
   q,tr=eval_curve(cur,tt);v=defm(q,tr);assert all(np.isfinite(x).all() for x in v)
   if first is None:first=v
   if prev is not None:maxstep=max(maxstep,max(float(np.linalg.norm(x-y,axis=1).max()) for x,y in zip(v,prev)))
   maxdisp=max(maxdisp,max(float(np.linalg.norm(x-y,axis=1).max()) for x,y in zip(v,R)));prev=v
   av=defm({k:vt[ii] for k,vt in analytic.items()});err=max(err,max(float(np.linalg.norm(x-y,axis=1).max()) for x,y in zip(v,av)))
   for x,p,r in zip(v,parts,rest_area):
    ax=area(x,p[4]);assert ax.min()>1e-12;ratio=ax/r;bad+=int(np.sum((ratio<.25)|(ratio>2.4)));ratio_min=min(ratio_min,float(ratio.min()));ratio_max=max(ratio_max,float(ratio.max()))
   tailpts=np.concatenate([x[p[0][:,0]<-26] for x,p in zip(v,parts)]);tail.append(tailpts.mean(0).tolist());
   if ii%round((len(sampled)-1)/8)==0:ss.append(combined(parts,v))
  assert err<.05 and bad==0, (name,t,err,bad,ratio_min,ratio_max)
  pb=max(float(np.linalg.norm(x-y,axis=1).max()) for x,y in zip(prev,first));assert pb<1e-5
  a=next(x for x in j['animations'] if x['name']==name);tail=np.array(tail)
  row['Clips'].append({'Name':name,'DurationSeconds':T,'SamplesPerSecond':RATE,'ActualEvaluatedKeyAndHalfKeyPoses':len(sampled),'FullRestResetChannels':len(cur),'ConstantTwoKeyChannels':const,'UniqueSamplers':len(a['samplers']),'MaxRotationStepDegrees':max(step),'MaxAngularSpeedDegreePerSec':max(speed),'EndpointRotationErrorDegrees':seam,'OneSidedAngularVelocitySeamErrorDegreePerSec':seamv,'EndpointSkinnedVertexErrorStud':pb,'MaxDisplacementFromRestStud':maxdisp,'MaxNeighbor40HzPoseVertexDisplacementStud':maxstep,'MaxSparseVsAnalyticContinuousDeformationErrorStud':err,'MinTriangleAreaRatio':ratio_min,'MaxTriangleAreaRatio':ratio_max,'InvalidOrExtremeTriangles':bad,'TailMeanLateralExcursionStud':float(np.ptp(tail[:,2])),'RootTranslationScaleExactRest':True,'NoRuntimeMeaningAssigned':True})
  poses[name]=ss
 return row,poses

def old_cruise_audit(j,d):
 name='Creature_Miremaw_A_Cruise';cur=decode_clip(j,d,name);duration=max(float(ts[-1]-ts[0]) for ts,v in cur.values());t0=min(float(ts[0]) for ts,v in cur.values());t1=max(float(ts[-1]) for ts,v in cur.values());parts,defm=setup_deform(j,d);vb=defm();v0=defm(*eval_curve(cur,t0));v1=defm(*eval_curve(cur,t1));seam=0.;step=0.;vel=0
 for (i,p),(ts,v) in cur.items():
  if p!='rotation':continue
  r=Rotation.from_quat(v);w=(r[:-1].inv()*r[1:]).as_rotvec()/np.diff(ts)[:,None];seam=max(seam,float(np.rad2deg((r[0].inv()*r[-1]).magnitude())));vel=max(vel,float(np.rad2deg(np.linalg.norm(w[0]-w[-1]))));step=max(step,float(np.rad2deg(np.linalg.norm((r[:-1].inv()*r[1:]).as_rotvec(),axis=1).max())))
 return {'Name':name,'RetainedExactly':True,'DurationSeconds':duration,'StartTimeSeconds':t0,'RotationEndpointErrorDegrees':seam,'EndpointSkinnedVertexErrorStud':max(float(np.linalg.norm(a-b,axis=1).max()) for a,b in zip(v0,v1)),'WorstOneSidedAngularVelocitySeamDifferenceDegreesPerSec':vel,'MaximumRotationSampleStepDegree':step,'Observation':'Pose closes, but visibly faster cadence and measurable seam velocity mismatch. Preserve the legacy approved clip; optional newly keyed slow glide avoids altering its existing binding.'}

def main():
 patch={'SourceOnly':True,'NativeStudioVerified':False,'GameplayActivated':False,'Rows':{}};rows=[];pose={};old=None
 for tier,sha in EXPECTED.items():
  f=SRC/f'Miremaw_OriginalVisual_{tier}.glb';orig=f.read_bytes();assert H(orig)==sha;j0,d0=read_bytes(orig);jj,dd,pt=author(j0,d0);raw=encode(jj,dd);fn=f'Miremaw_OriginalVisual_{tier}_OptionalIdleSlowGlide.glb';(P/'raw'/fn).write_bytes(raw);j,d=read_bytes(raw);row,ps=proof_tier(tier,orig,j0,d0,raw,j,d);rows.append(row);pose[tier]=ps
  if tier=='Near':old=old_cruise_audit(j0,d0)
  patch['Rows'][tier]={'OriginalFilename':f.name,'OriginalSHA256':sha,'DerivedFilename':fn,'DerivedSHA256':H(raw),**pt}; print(tier,'PASS',[(r['Name'],round(r['MaxSparseVsAnalyticContinuousDeformationErrorStud'],4),round(r['TailMeanLateralExcursionStud'],3),r['MinTriangleAreaRatio'],r['MaxTriangleAreaRatio']) for r in row['Clips']],flush=True)
 lod=[]
 for tier,sz in [('LOD1',160),('LOD2',64)]:
  for name in CLIPS:
   assert len(pose['Near'][name])==len(pose[tier][name])==9
   val=[]
   for i,(near,lo) in enumerate(zip(pose['Near'][name],pose[tier][name])):
    for eye in ([0,.1,1],[.45,.2,1],[1,.15,.35],[.45,-.5,1],[.01,1,.03]):
     a=mask(*near,eye,sz);b=mask(*lo,eye,sz);iou=float((a&b).sum()/(a|b).sum());val.append(iou);lod.append({'Tier':tier,'Clip':name,'CycleFraction':i/8,'Eye':eye,'NominalScreenLongitudinalPixel':sz,'SilhouetteIoU':iou})
   assert min(val)>(.97 if tier=='LOD1' else .94),(tier,name,min(val))
   print('LOD',tier,name,'min',min(val),'max',max(val),flush=True)
 pp=P/'EXACT_MIREMAW_OPTIONAL_VISUAL_MOTION_APPEND_PATCH.json';pp.write_text(json.dumps(patch,indent=2)+'\n')
 proof={'SourceOnly':True,'NativeStudioVerified':False,'GameplayActivated':False,'NoRuntimeStatesAssigned':True,'ApprovedOriginalGeometryAndAllHistoricalSourceClipsPreserved':True,'ExistingClipNameInventory':[a['name'] for a in read_bytes((SRC/'Miremaw_OriginalVisual_Near.glb').read_bytes())[0]['animations']],'ExistingCruise':old,'Authoring':{'Method':'Original parametric non-translating natural marine pose curves; stable forebody, delayed rear chain, slightly asymmetric fins, low-amplitude idle breathing, reduced distal caudal-fan flex to prevent material stretch, and finite-difference matched loop seam. 20Hz shared timestamps and two-key constant reset channels; exact linear/slerp sampling. No runtime state or semantics changed.','Skills':['Fieldkit art rig/neutral deformation/whole skeleton budget/fresh import','fwjelaa make-anim visual timing, curved arcs, overlap, loop first/last and export pose checks','Yoru Keyframe Coach: explicit loop phase, measurable seam, test in target reader (Roblox not available)'],'Clips':CLIPS,'AppendPatchSHA256':H(pp.read_bytes())},'Rows':rows,'AnimatedLODSilhouetteRows':lod}
 (P/'reports/ACTUAL_MIREMAW_OPTIONAL_VISUAL_IDLE_GLIDE_PROOF.json').write_text(json.dumps(proof,indent=2)+'\n');print('ALL PASS',flush=True)
if __name__=='__main__':main()
