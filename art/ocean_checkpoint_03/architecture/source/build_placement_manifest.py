"""Candidate only: bind exact validated source mesh bounds to Helm-certified
court proposals. Actual native collision admission remains separate.
"""
from pathlib import Path
import hashlib,json,math,itertools
ROOT=Path(__file__).resolve().parents[1]
raw=json.loads((ROOT/'architecture_binary_report.json').read_text())['Models']
placements=[
 ('Landmark_SunkenTerrace_A','SunlitShelf',[-28,-26.96,190],19,9.35,True),
 ('Landmark_RootmazeMonolith_A','Rootmaze',[204,-54.96,311],-165,7.5,False),
 ('Landmark_SaltglassShrine_A','SaltglassReach',[245,-47.96,-262],-54,9.5,True),
 ('Landmark_SunkenSkiff_A','SaltglassReach',[216,-47.96,-246],90,9,True),
 ('Landmark_DeepGeode_A','DeepGrotto',[-184,-124.96,412],30,9,False),
 ('Landmark_FallenStela_A','SunlitShelf',[-124,-26.96,144],123,5.5,False),
 ('Landmark_BrokenPedestal_A','SunlitShelf',[45,-26.96,184],94,5.5,False),
]
def bounds(lo,hi,pos,yaw):
 a=math.radians(yaw);c,s=math.cos(a),math.sin(a);pts=[]
 for x,y,z in itertools.product(*[(lo[i],hi[i])for i in range(3)]):
  pts.append([pos[0]+c*x+s*z,pos[1]+y,pos[2]-s*x+c*z])
 return {'Min':[min(p[i]for p in pts)for i in range(3)],'Max':[max(p[i]for p in pts)for i in range(3)]}
out=[]
for key,zone,pos,yaw,radius,vertical in placements:
 variants=[];height=0
 for typ in ('','_LOD1'):
  k=key+typ;r=raw[k];m=json.loads((ROOT/'models'/(k+'.json')).read_text())
  assert r['Radius']<radius and r['Zone']==zone;height=max(height,r['Height'])
  cs=[]
  for comp in m['Components']:
   mn,mx=comp['BlenderMin'],comp['BlenderMax'];lo=[mn[0],mn[2],-mx[1]];hi=[mx[0],mx[2],-mn[1]]
   cs.append({'Index':comp['Index'],'Group':comp['Group'],'Material':comp['Material'],'WorldAABB':bounds(lo,hi,pos,yaw)})
  variants.append({'Key':k,'RelativePath':'models/'+k+'.glb','SHA256':r['SHA256'],'Triangles':r['Triangles'],'MeshMax':r['MeshMax'],'Radius':r['Radius'],'Height':r['Height'],'WorldVisualAABB':bounds(r['Minimum'],r['Maximum'],pos,yaw),'ComponentVisualAABBs':cs})
 out.append({'Key':key,'ZoneId':zone,'Position':pos,'YawDegreesRoblox':yaw,'Scale':1,'ProposedConservativeReserveRadius':radius,'MaximumActualVisualHeight':height,'VerticalLayerPreviewOnly':vertical,'Variants':variants,'CollisionPolicy':'UNADMITTED visual geometry; require source convex proxy/native fit review before any gameplay activation. No invisible full-model box or loot/quest/target.'})
manifest={'SourceCommit':'334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56','Status':'Candidate art only, no native imports/asset IDs/gameplay deployment.','CanonicalTransform':'Blender (X,-Z,Y), glTF same X/Y/Z as Roblox; unit=stud.','WaterCollisionOrAuthorityChanged':False,'Placements':out}
(ROOT/'architecture_placement_candidates.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('CANDIDATE',len(out),'actual pairs;',sum(raw[x[0]]['Triangles']for x in placements),'near',sum(raw[x[0]+'_LOD1']['Triangles']for x in placements),'LOD1 triangles')
