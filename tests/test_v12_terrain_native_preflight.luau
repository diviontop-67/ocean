-- Native-shaped readonly template attribute/shape fixture. This is not an
-- imported Roblox asset or engine Hull collision/shape test. Actual metadata
-- used directly from all eight real regional GLBs and exact proxy source.
local rb=require('@lune/roblox');local V,CF=rb.Vector3,rb.CFrame
Vector3,CFrame=V,CF
local W=require('../src/overhaul_world/WorldConfig');local C=require('../src/submarine/SubmarineConfig')
local A=require('../src/overhaul_world/TerrainAdmission');local L=require('../src/overhaul_world/TerrainDataLoader');local I=require('../src/overhaul_world/TerrainGeometryIndex');local G=require('../src/overhaul_world/TerrainConvexRules')
local n=0;local function ck(v,s)n+=1;assert(v,s)end
local function node(class,name)
 local o={Name=name,ClassName=class,Children={},Attrs={},Archivable=true}
 function o:IsA(k)return k==self.ClassName or (k=='BasePart'and (self.ClassName=='Part'or self.ClassName=='MeshPart'))end
 function o:GetChildren()return table.clone(self.Children)end
 function o:GetDescendants()local out={};local function visit(p)for _,v in ipairs(p.Children)do out[#out+1]=v;visit(v)end end;visit(self);return out end
 function o:GetAttribute(k)return self.Attrs[k]end
 function o:SetAttribute(k,v)self.Attrs[k]=v end
 function o:Add(v)self.Children[#self.Children+1]=v;v.Parent=self;return v end
 function o:Remove(v)local i=table.find(self.Children,v);assert(i);table.remove(self.Children,i);v.Parent=nil end
 return o
end
local function att(v,sha)
 v:SetAttribute('TT_TerrainCandidateDigest',I.CandidateDigest);v:SetAttribute('TT_TerrainImportVerified',true);v:SetAttribute('TT_TerrainSourceSHA256',sha)
end
local function part(id,ord,b,proxy)
 local p=node('MeshPart',id..'__fixture'..ord)
 p.CFrame=CF.new(V.new((b[1]+b[4])/2,(b[2]+b[5])/2,(b[3]+b[6])/2));p.Size=V.new(b[4]-b[1],b[5]-b[2],b[6]-b[3])
 -- Thin authored primitive can be planar; a native MeshPart minimum axis
 -- size is nonzero. Preserve tight exact bounds tolerance around center.
 p.Size=V.new(math.max(p.Size.X,.001),math.max(p.Size.Y,.001),math.max(p.Size.Z,.001))
 p.MeshId='rbxassetid://12345' -- isolated metadata mock only; no asset requests.
 p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false
 p.CollisionFidelity={Name=if proxy then 'Hull'else 'Default'}
 p:SetAttribute('TT_TerrainNodeId',id);p:SetAttribute('TT_TerrainPrimitiveOrdinal',ord);p:SetAttribute('TT_TerrainMeshVerified',true);return p
end
local root=node('Folder','Templates');local visual=root:Add(node('Folder','TerrainVisuals'));att(visual,nil)
local near=visual:Add(node('Folder','Near'));local far=visual:Add(node('Folder','LOD1'));local proxy=root:Add(node('Model','TerrainCollisionCandidate'));att(proxy,I.ProxySHA256)
local sample,splitSample,regionSample,proxySample
local expectedMeshParts=0
for _,tier in ipairs({'Near','LOD1'})do for _,region in ipairs(I.VisualRegions)do
 local m=L.Visual(tier,region);local rr=(if tier=='Near'then near else far):Add(node('Model',region));att(rr,m.SHA256)
 for id,row in pairs(m.Nodes)do
  -- Exercise actual verified combined native node and full ordinal-split
  -- shape alternatives; all primitive bounds read from real GLB data.
  if #row[2]>1 and (expectedMeshParts%3==0 or splitSample==nil)then
   local group=rr:Add(node('Model',id));for ord,b in ipairs(row[2])do local q=group:Add(part(id,ord,b,false));if not splitSample then splitSample=q end;expectedMeshParts+=1 end
  else local q=rr:Add(part(id,0,row[1],false));if not sample then sample=q;regionSample=rr end;expectedMeshParts+=1 end
 end
end end
local geometry=G.new();for fid in pairs(I.FormationIndex)do
 for _,c in ipairs(assert(geometry:ComponentsFor(fid)))do local q=proxy:Add(part(c[1],0,c[2],true));proxySample=proxySample or q;expectedMeshParts+=1 end
end;geometry:Destroy()
local function run(opts)
 return A.Preflight(opts or {Requested=true,PrivateStudio=true,Templates=root,WorldConfig=W,Frames=C.Frames})
end
local function status(expected,r)ck(r.Status==expected,'status '..r.Status..' wanted '..expected..': '..tostring(r.Failures[1]and r.Failures[1].Reason));ck(r.Admitted==false and r.NativeParityRequired==true,'No Stage-1 activation under any marker')end
status('Disabled',run({Requested=false}));status('PrivateStudioRequired',run({Requested=true,PrivateStudio=false,Templates=root}));status('MissingTerrainRegistry',run({Requested=true,PrivateStudio=true}))
local complete=run();status('TemplatesAndSourcePassed_NativeParityPending',complete);ck(complete.SourcePreview and complete.VisualNodes==1119 and complete.ProxyNodes==1850 and complete.MeshParts==expectedMeshParts and complete.Placement.Checks==114,'Actual complete native-shaped source registry proof');ck(not rawget(W,"TerrainCandidate"),'Canonical config untouched')
local old=visual:GetAttribute('TT_TerrainImportVerified');visual:SetAttribute('TT_TerrainImportVerified',false);status('UnverifiedTerrainRegistry',run());visual:SetAttribute('TT_TerrainImportVerified',old)
local h=regionSample:GetAttribute('TT_TerrainSourceSHA256');regionSample:SetAttribute('TT_TerrainSourceSHA256',string.rep('0',64));status('RejectedVisualTemplates',run());regionSample:SetAttribute('TT_TerrainSourceSHA256',h)
local oldCf=sample.CFrame;sample.CFrame=sample.CFrame+V.new(.4,0,0);status('RejectedVisualTemplates',run());sample.CFrame=oldCf
local oldId=sample.MeshId;sample.MeshId='';status('RejectedVisualTemplates',run());sample.MeshId=oldId
local oldClass=sample.ClassName;sample.ClassName='Part';status('RejectedVisualTemplates',run());sample.ClassName=oldClass
local oldQuery=sample.CanQuery;sample.CanQuery=true;status('RejectedVisualTemplates',run());sample.CanQuery=oldQuery
local oldOrdinal=splitSample:GetAttribute('TT_TerrainPrimitiveOrdinal');splitSample:SetAttribute('TT_TerrainPrimitiveOrdinal',0);status('RejectedVisualTemplates',run());splitSample:SetAttribute('TT_TerrainPrimitiveOrdinal',oldOrdinal)
local oldParent=splitSample.Parent;oldParent:Remove(splitSample);status('RejectedVisualTemplates',run());oldParent:Add(splitSample)
local bad=regionSample:Add(node('Script','unexpected'));status('RejectedVisualTemplates',run());regionSample:Remove(bad)
local oldFidelity=proxySample.CollisionFidelity;proxySample.CollisionFidelity={Name='Box'};status('RejectedCollisionTemplates',run());proxySample.CollisionFidelity=oldFidelity
local oldPos=proxySample.CFrame;proxySample.CFrame=oldPos+V.new(0,1,0);status('RejectedCollisionTemplates',run());proxySample.CFrame=oldPos
local missing=proxySample.Parent;missing:Remove(proxySample);status('RejectedCollisionTemplates',run());missing:Add(proxySample)
local fake=root:Add(node('Model','TerrainCollisionCandidate'));status('MissingTerrainRegistry',run());root:Remove(fake)
local after=run();status('TemplatesAndSourcePassed_NativeParityPending',after);ck(after.VisualNodes==complete.VisualNodes and after.ProxyNodes==complete.ProxyNodes and after.MeshParts==complete.MeshParts,'Restore exact shape; identity-only read, never clone/destroy authored template')
print('PASS actual authored Stage-1 native-shaped terrain preflight',n,'native-shaped mesh parts',after.MeshParts,'canonical checks',after.Placement.Checks,'no active collision or live import')
-- Generated chunk map must agree with the full actual near/far metadata,
-- not duplicate hand-maintained magic node totals. Negative mutations
-- exercise the same validator called in explicit private staging.
local function deep(x)
 if type(x)~="table"then return x end
 local copy={};for k,v in pairs(x)do copy[k]=deep(v)end;return copy
end
local visual={Near={},LOD1={}}
for _,tier in ipairs({"Near","LOD1"})do for _,region in ipairs(I.VisualRegions)do visual[tier][region]=L.Visual(tier,region)end end
local chunks=require("../src/overhaul_world/TerrainChunkManifest")
local summary,reason=A.ValidateVisualChunkMetadata(visual,chunks);ck(summary~=nil,tostring(reason))
ck(summary.ChunkCount==166 and summary.IndexedNearFormationNodes==229 and summary.NearNodes==672 and summary.FarNodes==447 and summary.VisualNodes==1119 and summary.NearTriangles==1055642 and summary.FarTriangles==378006,"Exact generated art chunk totals")
ck(complete.VisualSourceSummary.ChunkCount==summary.ChunkCount and complete.VisualNodes==summary.VisualNodes and complete.ProxyNodes==I.ComponentCount,"Native-shaped preflight records verified chunk coverage")
local key,original=next(chunks)
local function reject(edit,expected)
 local draft=deep(chunks);edit(draft)
 local actual,why=A.ValidateVisualChunkMetadata(visual,draft);ck(not actual and why==expected,tostring(why))
end
reject(function(d)d[key]=nil end,"IncompleteChunkCoverage")
reject(function(d)d[key][3]+=1 end,"ChunkTriangleCountMismatch")
reject(function(d)d[key][4]+=1 end,"ChunkTriangleCountMismatch")
reject(function(d)d[key][1][1]-=.5 end,"ChunkUnionBoundsMismatch")
reject(function(d)table.insert(d[key][2],d[key][2][1])end,"UnknownDuplicateOrCrossRegionChunkNode")
reject(function(d)local v=d[key];d[key]=nil;d["WrongRegion/0/0"]=v end,"UnknownDuplicateOrCrossRegionChunkNode")
local ownedChunk
for k,c in pairs(chunks)do for _,name in ipairs(c[2])do if I.FormationIndex[name]then ownedChunk=k;break end end;if ownedChunk then break end end
ck(ownedChunk~=nil,"Actual indexed interior formation chunk")
local region=ownedChunk:match("^([^/]+)/")
reject(function(d)local v=d[ownedChunk];d[ownedChunk]=nil;d[region.."/999/999"]=v end,"ChunkFormationCellMismatch")
local bad=deep(visual);bad.Near[I.VisualRegions[1]].Count+=1;local q,why=A.ValidateVisualChunkMetadata(bad,chunks);ck(not q and why=="VisualRegionCountMismatch",tostring(why))
bad=deep(visual);local row=next(bad.LOD1[I.VisualRegions[1]].Nodes);bad.LOD1[I.VisualRegions[1]].Nodes.UnmatchedFarNode=bad.LOD1[I.VisualRegions[1]].Nodes[row];bad.LOD1[I.VisualRegions[1]].Nodes[row]=nil
q,why=A.ValidateVisualChunkMetadata(bad,chunks);ck(not q and why=="OrphanOrCrossRegionFarNode",tostring(why))
print("PASS exact terrain visual chunk membership, bounds, triangle/count and stale-source regressions")
