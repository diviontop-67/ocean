#!/usr/bin/env python3
"""Fresh reimport independent of the exporter. Verify actual skin, weight,
UV, every loop, geometry envelope, stitched bilateral eyes, LOD shape and
source-specific visible anatomy without asserting native Studio import.
"""
from pathlib import Path
import sys,json,math,argparse,struct,hashlib
sys.path.insert(0,str(Path(__file__).resolve().parent))
import bpy,numpy as np
from mathutils import Vector
from build_starter_specialists import S
import verify_creatures as vc
import verify_eye_topology as ve
P=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def metadata(path):
 b=path.read_bytes();g=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]]);return g

def geometry_species_proof(path,key,s,r,rest,faces):
 g=metadata(path);m=g['materials'];assert len(m)==1,(path,'single atlas/material budget',len(m));pbr=m[0]['pbrMetallicRoughness'];assert 'baseColorTexture'in pbr and 'metallicRoughnessTexture'not in pbr and 'normalTexture'not in m[0] and len(g['images'])==1,(path,'original color-only')
 assert (m[0].get('alphaMode')=='BLEND')==(key=='GlassCatfish'),(path,'actual alpha transparency semantics',m[0]);dim=np.asarray(r['rest_dims_Blender_X_Y_Z']);L=s['L'];bones=set(b.name for o in bpy.context.scene.objects if o.type=='ARMATURE' for b in o.data.bones)
 # Exact detached assets have no authority. Confirm anatomy on imported
 # vertices and actual weighted armature, not only manifest assertions.
 assert set(['Head','Spine_01','Spine_02','Spine_03','Spine_04','Tail_01','Tail_02','Tail_03','Pectoral_R','Pectoral_L','Pelvic_R','Pelvic_L'])<=bones
 if key=='GlassCatfish':
  assert {'Anal','Barbel_R_01','Barbel_L_01'}<=bones and dim[2]/L<.30,(key,dim,bones)
  # Long ventral sail beneath x range; distinct actual tail and whiskers.
  ix=rest[(rest[:,0]<L*.23)&(rest[:,0]>-L*.20)&(rest[:,2]<-L*.074)];assert len(ix)>12,(path,'actual anal membrane too short')
  assert np.max(np.abs(rest[(rest[:,0]<L*.30)&(rest[:,0]>L*.12),1]))>.12*L,(path,'missing extended barbels')
 elif key=='DwarfAnchorCatfish':
  assert dim[1]/L>.68 and dim[2]/L<.34 and {'Barbel_L_01','Barbel_R_01','Barbel_L_02','Barbel_R_02'}<=bones,(path,'flat broad anchor silhouette',dim,bones)
 elif key=='HillstreamLoach':
  assert dim[1]/L>.60 and dim[2]/L<.29 and dim[1]>2.4*dim[2],(path,'actual flattened disc silhouette',dim)
  for x,y in ((.21,.25),(-.04,.24)):
   for sign in (-1,1):
    assert len(rest[(abs(rest[:,0]/L-x)<.12)&(rest[:,1]/L*sign>y)])>4,(path,'paired disc fins missing')
 elif key=='RanchuGoldfish':
  assert 'Dorsal'not in bones and dim[2]/L>.40 and dim[1]/L>.38,(path,'round dorsal-less body',dim,bones)
  # Tail physical double fan extends rearward at separated left/right,
  # each has both dorsal and ventral lobe; no fake single caudal colorway.
  for side in (-1,1):
   for zsign in (-1,1):assert len(rest[(rest[:,0]<-L*.38)&(rest[:,1]*side>L*.12)&(rest[:,2]*zsign>L*.07)])>2,(path,'missing distinct real twin tail lobe',side,zsign)
 elif key=='JuvenileKoi':
  assert 'Dorsal'in bones and {'Barbel_R_01','Barbel_R_02','Barbel_L_01','Barbel_L_02'}<=bones and dim[2]/L<.43 and dim[1]/L<.42,(path,'actual koi body/mouth/dorsal anatomy',dim,bones)
 return {'ColorAtlasImages':len(g['images']),'ActualAlphaMode':m[0].get('alphaMode','OPAQUE'),'TrueMorphologyProof':True,'ActualBoneCount':len(bones)}

def main():
 args=argparse.ArgumentParser();args.add_argument('--species',default=','.join(S));a=args.parse_args(sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else []);allv=[]
 for key in a.species.split(','):
  s=S[key];d=P/'models'/s['key'];rows=[];geo=[]
  for lod in (0,1,2):
   p=d/(s['key']+(''if lod==0 else '_LOD'+str(lod))+'.glb');r,v,f=vc.verify(p,s);detail=geometry_species_proof(p,key,s,r,v,f);eye=ve.verify(p,False);rows.append({'SourceKey':s['key'],'Tier':lod,'ActualReimport':r,'Anatomy':detail,'IntegratedEye':eye});geo.append((v,f));print('SPECIALIST ACTUAL VERIFIED',key,lod,r['triangles'],eye['sharedSkullEyePositions'],flush=True)
  assert rows[0]['ActualReimport']['triangles']>rows[1]['ActualReimport']['triangles']>rows[2]['ActualReimport']['triangles'];lods=[]
  for i in (1,2):
   v,f=geo[0];w,g=geo[i];p1,m1=vc.dist(v,f,w,g);p2,m2=vc.dist(w,g,v,f);assert max(p1,p2)<.04*s['L'],(key,i,p1,p2);lods.append({'Tier':i,'NearToFarP95':p1,'FarToNearP95':p2,'P95FractionLength':max(p1,p2)/s['L'],'MaximumDeviation':max(m1,m2)})
  report={'SpeciesKey':key,'SourceVisualKey':s['key'],'NativeStudioVerified':False,'Variants':rows,'BidirectionalActualLODSurface':lods};(d/(s['key']+'_AllLODs_ActualVerified.json')).write_text(json.dumps(report,indent=2));allv.append(report)
 (P/'reports'/'STARTER_SPECIALISTS_ACTUAL_GEOMETRY_PROOF.json').write_text(json.dumps({'Schema':'StarterSpecialistNativeCandidateArtProofV1','Species':allv,'GLBs':sum(len(r['Variants'])for r in allv),'NativeStudioVerified':False,'GameplayBindingsChanged':False},indent=2));print('STARTER SPECIALIST ACTUAL COMPLETE',len(allv),flush=True)
if __name__=='__main__':main()
