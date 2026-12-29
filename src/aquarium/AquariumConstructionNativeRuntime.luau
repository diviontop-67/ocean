--!nonstrict
-- Server-only optional native assembly. Never manufactures a MeshId, native
-- receipt, geometric placement or wet/route proof. Default config is OFF.
-- Actual operator receipt and independently verified native presentation
-- adapter must both be supplied before any paid schema is admitted.
local R={};R.__index=R
local function hash(v)return type(v)=='string'and #v==64 and not v:find('[^0-9a-f]')end
local function int(v,lo,hi)return type(v)=='number'and v==math.floor(v)and v>=lo and v<=hi end
local function nativeId(v)return type(v)=='string'and #v<=40 and v:match('^rbxassetid://[1-9]%d+$')~=nil end
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<1e7 end
local function vector(v)return typeof(v)=='Vector3'and finite(v.X)and finite(v.Y)and finite(v.Z)end
local function frame(v)if typeof(v)~='CFrame'then return false end;for _,n in ipairs({v:GetComponents()})do if not finite(n)then return false end end;return true end
local function close(a,b)return vector(a)and vector(b)and(a-b).Magnitude<=.002 end
local function sameFrame(a,b)if not frame(a)or not frame(b)then return false end;local x,y={a:GetComponents()},{b:GetComponents()};for i=1,12 do if math.abs(x[i]-y[i])>.002 then return false end end;return true end
local function model(v)return typeof(v)=='Instance'and (v:IsA('Model')or v:IsA('MeshPart'))end
local function rootFrame(v)return if v:IsA('Model')then v:GetPivot()else v.CFrame
end
local function ownedRecord(self,uid,a,revision)
 local r=type(a)=='table'and self.Records[a.PlotId]
 return if r and r.OwnerUserId==uid and r.Generation==a.Generation and r.Revision==revision and r.Folder.Parent==r.Plot and r.Plot.Parent~=nil then r else nil
end
local function serverStorage()
 local ok,root=pcall(function()return game:GetService('ServerStorage')end)
 return if ok and typeof(root)=='Instance'and root:IsA('ServerStorage')then root else nil
end
local function inStorage(registry,root)
 return typeof(registry)=='Instance'and typeof(root)=='Instance'and root:IsA('ServerStorage')and registry:IsDescendantOf(root)
end
local function installedParents(record)
 if not record or record.Installed~=true or record.Folder.Parent~=record.Plot then return false end
 for id in pairs(record.Owned)do local m=record.Models[id];if not m or m.Parent~=record.Folder then return false end end
 return true
end
local function callYes(fn,...)
 local ok,v=pcall(fn,...);return ok and v==true
end
-- Canonical exact relative paths. Duplicate or delimiter-containing names
-- are deliberately unsupported rather than guessing which imported leaf.
local function path(root,leaf)
 if root==leaf then return '.' end
 local parts={};local node=leaf
 while node and node~=root do
  if #parts>=16 or #node.Name<1 or #node.Name>100 or string.find(node.Name,'/',1,true)then return nil end
  table.insert(parts,1,node.Name);node=node.Parent
 end
 return if node==root then table.concat(parts,'/')else nil
end
local function verifyTemplate(root,row)
 if not model(root)or root.Archivable~=true or type(row)~='table'or type(row.Leaves)~='table'or not frame(row.PlotLocalCFrame)then return false end
 local rootCF=rootFrame(root);if not frame(rootCF)then return false end
 local nodes=root:GetDescendants();if #nodes>256 then return false end
 nodes[#nodes+1]=root
 local found={};local real=0
 for _,node in ipairs(nodes)do
  if node.Archivable~=true then return false end
  if node:IsA('BasePart')then
   local key=path(root,node);local leaf=key and row.Leaves[key]
   if not leaf or found[key]or not close(node.Size,leaf.Size)or not sameFrame(rootCF:ToObjectSpace(node.CFrame),leaf.LocalCFrame)or node.Anchored~=true or node.CanTouch~=false then return false end
   found[key]=true
   if node:IsA('MeshPart')then
    -- Loaded MeshSize and independently recorded real MeshId are mandatory.
    if leaf.Kind~='Mesh' or not nativeId(leaf.MeshId)or node.MeshId~=leaf.MeshId or not vector(node.MeshSize)or math.min(node.MeshSize.X,node.MeshSize.Y,node.MeshSize.Z)<=0 or not close(node.MeshSize,leaf.MeshSize) or node.CanCollide or node.CanQuery or node.Transparency>=1 then return false end
    real+=1
   elseif node:IsA('Part')or node:IsA('WedgePart')then
    -- Only receipt-approved invisible physical proxies; not fake art.
    if leaf.Kind~='Proxy'or node.ClassName~=leaf.ClassName or node.Transparency~=1 or node.CanCollide~=true or node.CanQuery~=true then return false end
   else return false end
  elseif not (node:IsA('Model')or node:IsA('Folder')or node:IsA('SurfaceAppearance')or node:IsA('Attachment'))then return false end
 end
 if real==0 then return false end
 for k in pairs(row.Leaves)do if not found[k]then return false end end
 return true
end
function R.PlanPaid(domain,bits,prior)
 local want=domain:Decode(bits);local old=if prior==nil then {}else domain:Decode(prior);if not want or not old then return nil end
 for id in pairs(old)do if not want[id]then return nil end end
 local out={};for _,id in ipairs(domain.FullOrder)do if want[id]and not old[id]then out[#out+1]=id end end
 return out,want
end
function R.new(o)
 if type(o)~='table'or type(o.Domain)~='table'or type(o.Receipt)~='table'or typeof(o.NativeTemplates)~='Instance'or not o.NativeTemplates:IsA('Folder') then return nil,'NativeReceiptRequired'end
 local receipt=o.Receipt;local d=o.Domain
 if receipt.NativeVerified~=true or receipt.CatalogVersion~=d.CatalogVersion or receipt.EditionSHA256~=d.SourceSHA256 or receipt.LayoutSHA256~='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879' or not hash(receipt.SourceManifestSHA256)or type(receipt.Rows)~='table' then return nil,'NativeReceiptEditionMismatch'end
 if type(o.VerifyPlacementReceipt)~='function'or type(o.ApplyVerifiedPlotPresentation)~='function'or type(o.ReadInstalledNativeReadiness)~='function'or type(o.ClearVerifiedPlotPresentation)~='function'then return nil,'NativePlacementAndRouteAdapterRequired'end
 local storage=serverStorage();if not inStorage(o.NativeTemplates,storage)then return nil,'ServerStorageRequired'end
 local names,rows={},{};local count=0
 for id,row in pairs(receipt.Rows)do
  count+=1;if count>884 or not d.Rows[id]or type(row)~='table'or row.PieceId~=id or not hash(row.SourceSHA256)or type(row.TemplateName)~='string'or #row.TemplateName>100 or names[row.TemplateName] then return nil,'InvalidNativeReceiptRow'end
  local template=o.NativeTemplates:FindFirstChild(row.TemplateName)
  local ok,valid=pcall(verifyTemplate,template,row)
  if not ok or not valid or not callYes(o.VerifyPlacementReceipt,id,row,template,receipt.SourceManifestSHA256) then return nil,'UnverifiedNativePiece:'..id end
  if not inStorage(o.NativeTemplates,storage)or template.Parent~=o.NativeTemplates or o.NativeTemplates:FindFirstChild(row.TemplateName)~=template then return nil,'StaleNativeReceipt:'..id end
  local rechecked,stillValid=pcall(verifyTemplate,template,row);if not rechecked or not stillValid then return nil,'StaleNativeReceipt:'..id end
  names[row.TemplateName]=true;rows[id]={Template=template,Receipt=row}
 end
 if count~=884 then return nil,'IncompleteNativeReceipts'end
 return setmetatable({Domain=d,Rows=rows,Registry=o.NativeTemplates,ServerStorage=storage,Receipt=receipt,VerifyPlacement=o.VerifyPlacementReceipt,ApplyPresentation=o.ApplyVerifiedPlotPresentation,ReadReadiness=o.ReadInstalledNativeReadiness,ClearPresentation=o.ClearVerifiedPlotPresentation,Records={},Busy={},PreviewRecords=setmetatable({}, {__mode="k"}),Ready=true},R)
end
function R:IsReady()return self.Ready==true and inStorage(self.Registry,self.ServerStorage)end
function R:_verified(id)
 local row=self.Rows[id];if not self:IsReady()or not row or row.Template.Parent~=self.Registry or self.Registry:FindFirstChild(row.Receipt.TemplateName)~=row.Template then return nil end
 local ok,valid=pcall(verifyTemplate,row.Template,row.Receipt)
 if not ok or not valid or not callYes(self.VerifyPlacement,id,row.Receipt,row.Template,self.Receipt.SourceManifestSHA256) then return nil end
 -- Independently supplied verification may yield. Retest the same real
 -- loaded instance and exact metadata after returning from the adapter.
 if not self:IsReady()or self.Rows[id]~=row or row.Template.Parent~=self.Registry or self.Registry:FindFirstChild(row.Receipt.TemplateName)~=row.Template then return nil end
 local checked,stillValid=pcall(verifyTemplate,row.Template,row.Receipt)
 return if checked and stillValid then row else nil
end
function R:IsPlotReady(uid,a,revision)
 local r=ownedRecord(self,uid,a,revision);return self:IsReady()and r~=nil and not self.Busy[a.PlotId]and installedParents(r)
end
function R:CanPurchase(uid,a,id,revision)
 local r=ownedRecord(self,uid,a,revision)
 if not r or not self:IsPlotReady(uid,a,revision)or r.Owned[id]then return false end
 local row=self:_verified(id)
 -- Physical plot readiness can change without a profile revision. Never
 -- authorize a debit from a stale, removed or replaced installed record.
 return row~=nil and self.Rows[id]==row and ownedRecord(self,uid,a,revision)==r and self:IsPlotReady(uid,a,revision)and not r.Owned[id]
end
function R:_clearPlot(plot,generation)
 local id=plot:GetAttribute('PlotId');local prior=self.Records[id]
 if not prior then return true end
 if prior.Plot~=plot or not int(generation,prior.Generation+1,1e12)then return false end
 prior.Installed=false
 if not callYes(self.ClearPresentation,plot,prior.Generation)then return false end
 self.Records[id]=nil
 for player,preview in pairs(self.PreviewRecords)do if preview.PlotId==id and preview.Generation==prior.Generation then self.PreviewRecords[player]=nil;preview.Folder:Destroy()end end
 prior.Folder:Destroy()
 return true
end
function R:ClearPlot(plot,generation)
 local id=plot:GetAttribute('PlotId');if self.Busy[id]then return false end
 self.Busy[id]=true;local ok,result=pcall(self._clearPlot,self,plot,generation);self.Busy[id]=nil;return ok and result==true
end
-- Actual paid-water readiness may exist before durable public commission.
-- Stamp public visibility only from the CONFIRMED server profile projection,
-- not from proposed adapter routes/candidate proofs. Clear early route flags
-- even for precommissioned candidate tank models.
function R.StampPublicTanks(plot,state)
 local rooms=plot:FindFirstChild('Rooms')
 if not rooms or type(state)~='table'or type(state.PublicTanks)~='table'or type(state.PublicRooms)~='table'or type(state.PrivateTanks)~='table'or type(state.Tanks)~='table'then return false end
 local seen={}
 for _,room in ipairs(rooms:GetChildren())do
  for _,tank in ipairs(room:GetChildren())do
   local id=tank:GetAttribute('TankId')
   if tank:IsA('Model')and type(id)=='string'then
    local row=state.Tanks[id]
    local public=state.PublicTanks[id]==true and state.PrivateTanks[id]==true and type(row)=='table'and row.RoomId==room.Name and state.PublicRooms[room.Name]==true and tank.Name==id and room:GetAttribute('Unlocked')==true and not seen[id]
    if public then seen[id]=true end
    tank:SetAttribute('TT_ConstructionPublicTank',public==true)
    tank:SetAttribute('TT_ConstructionPublicGeneration',state.Generation)
    tank:SetAttribute('TT_ConstructionPublicRevision',state.Revision)
   end
  end
 end
 for id in pairs(state.PublicTanks)do if not seen[id]then return false end end
 return true
end
function R:_installPlot(plot,cf,state)
 if not self:IsReady()or not frame(cf)or type(state)~='table'or state.CatalogVersion~=self.Domain.CatalogVersion or state.PlotId~=plot:GetAttribute('PlotId')or not int(state.OwnerUserId,1,9007199254740991)or not int(state.Generation,1,1e12)or not int(state.Revision,0,1e12)then return false,'InvalidConstructionWorldState'end
 local id=state.PlotId;local prior=self.Records[id]
 if prior and (prior.Plot~=plot or state.Generation<prior.Generation or (state.Generation==prior.Generation and(state.OwnerUserId~=prior.OwnerUserId or state.Revision<prior.Revision)))then return false,'StaleConstructionWorldState'end
 local same=prior and prior.Generation==state.Generation
 if same and prior.Folder.Parent~=plot then return false,'InstalledPaidFolderLost'end
 if same and state.Revision==prior.Revision and state.PurchasedBits~=prior.Bits then return false,'ConflictingInstalledBits'end
 local additions,want=R.PlanPaid(self.Domain,state.PurchasedBits,same and prior.Bits or nil)
 if not additions then return false,'InvalidInstalledBits'end
 local stage={}
 for _,pieceId in ipairs(additions)do
  local row=self:_verified(pieceId);if not row then for _,m in pairs(stage)do m:Destroy()end;return false,'PaidNativePieceUnavailable'end
  local clone=nil
  local ok,verified=pcall(function()
   clone=row.Template:Clone()
   -- Reverify the detached clone before changing its root pose; a partial
   -- or omitted native leaf must not become installed paid geometry.
   if not verifyTemplate(clone,row.Receipt)then return false end
   clone.Name=pieceId
   local target=cf*row.Receipt.PlotLocalCFrame
   if clone:IsA('Model')then clone:PivotTo(target)else clone.CFrame=target end
   clone:SetAttribute('TT_ConstructionPieceId',pieceId);clone:SetAttribute('TT_ConstructionGeneration',state.Generation)
   return true
  end)
  if not ok or verified~=true then if clone then clone:Destroy()end;for _,m in pairs(stage)do m:Destroy()end;return false,'PaidNativeCloneFailed'end
  stage[pieceId]=clone
 end
 -- A yielding placement check cannot replace another installation.
 if self.Records[id]~=prior or plot.Parent==nil then for _,m in pairs(stage)do m:Destroy()end;return false,'StaleConstructionWorldState'end
 if not same and prior then
  if not self:_clearPlot(plot,state.Generation)then for _,m in pairs(stage)do m:Destroy()end;return false,'NativePresentationClearFailed'end
 end
 local r=if same then prior else nil
 if not r then
  if plot:FindFirstChild('TT_GranularPaidPieces')then for _,m in pairs(stage)do m:Destroy()end;return false,'NativePaidFolderOccupied'end
  local f=Instance.new('Folder');f.Name='TT_GranularPaidPieces';f.Parent=plot
  r={Plot=plot,Folder=f,OwnerUserId=state.OwnerUserId,Generation=state.Generation,Models={}};self.Records[id]=r
 end
 r.Installed=false;r.Proof=nil
 for pieceId,m in pairs(stage)do m.Parent=r.Folder;r.Models[pieceId]=m end
 r.Revision=state.Revision;r.Bits=state.PurchasedBits;r.Owned=want;r.State=state
 -- Real markers/barriers/wet geometry and dry routes must be installed by
 -- the independently certified native adapter. No legacy rooms or path
 -- guesses. A failed adapter leaves paid bits intact but closes readiness.
 local ok=callYes(self.ApplyPresentation,plot,cf,state,r.Models)
 if self.Records[id]~=r or r.State~=state then return false,'StaleNativePresentation'end
 if ok then ok=R.StampPublicTanks(plot,state)end
 r.Installed=ok
 if not ok then return false,'NativePresentationUnavailable'end
 return true
end
function R:InstallPlot(plot,cf,state)
 local id=plot:GetAttribute('PlotId');if type(id)~='string'or self.Busy[id]then return false,'NativePlotBusy'end
 self.Busy[id]=true;local ok,result,why=pcall(self._installPlot,self,plot,cf,state);self.Busy[id]=nil
 return if ok then result else false,if ok then why else 'NativeAssemblyError'
end
function R:ReadCommissionProof(uid,a,revision)
 local r=ownedRecord(self,uid,a,revision)
 if not r or not self:IsPlotReady(uid,a,revision)then return nil end
 local ok,p=pcall(self.ReadReadiness,r.Plot,r.State,r.Models)
 if not ok or ownedRecord(self,uid,a,revision)~=r or not self:IsPlotReady(uid,a,revision)or not self.Domain:ValidateProofShape(p)or p.OwnerUserId~=uid or p.Generation~=a.Generation or p.PlotId~=a.PlotId or p.Revision~=revision then return nil end
 return p
end
function R:IsPublicReady(uid,a,revision)
 local r=ownedRecord(self,uid,a,revision)
 local p=r and self:ReadCommissionProof(uid,a,revision)
 if not p or not self.Domain:VerifiedPublicConnectivity(p,r.Bits)then return false end
 for id in pairs(r.State.PublicRooms)do if not p.PublicRooms[id]then return false end end
 for id in pairs(r.State.PublicTanks)do if not p.PublicTanks[id]then return false end end
 return true
end
-- Replicate at most twelve currently offered previews to the owning
-- PlayerGui, never all 884 templates to ReplicatedStorage/mobile clients.
-- Source verified visual leaves only; server purchase still rechecks the
-- authoritative native binding independently.
function R:PublishPreviews(player,uid,owner)
 local gui=player and player:FindFirstChildOfClass('PlayerGui')
 local v=type(owner)=='table'and owner.OwnerUserId==uid and owner.Aquarium and owner.Aquarium.ConstructionView
 local record=self.PreviewRecords[player]
 local r=type(owner)=='table'and ownedRecord(self,uid,owner,owner.Revision)
 if not gui or not r or not r.Installed or type(v)~='table'or v.NativeReady~=true or v.CatalogVersion~=self.Domain.CatalogVersion or type(v.Next)~='table'or #v.Next>12 then
  if record then self.PreviewRecords[player]=nil;record.Folder:Destroy()end
  return false
 end
 if record and(record.Folder.Parent~=gui or record.Generation~=owner.Generation or record.PlotId~=owner.PlotId)then self.PreviewRecords[player]=nil;record.Folder:Destroy();record=nil end
 if not record then
  if gui:FindFirstChild('TT_ConstructionPreviews')then return false end
  local f=Instance.new('Folder');f.Name='TT_ConstructionPreviews'
  f:SetAttribute('Generation',owner.Generation);f:SetAttribute('PlotId',owner.PlotId);f:SetAttribute('OwnerUserId',uid);f.Parent=gui
  record={Folder=f,Generation=owner.Generation,PlotId=owner.PlotId,Models={}};self.PreviewRecords[player]=record
 end
 local want={}
 for _,offer in ipairs(v.Next)do
  local id=type(offer)=='table'and offer.PieceId;local row=id and self.Rows[id]
  if row and not r.Owned[id]then
   want[id]=true;local current=record.Models[id]
   if not current or current.Parent~=record.Folder then
    local checked,valid=pcall(verifyTemplate,row.Template,row.Receipt)
    if checked and valid and row.Template.Parent==self.Registry then
     local ok,clone=pcall(function()
      local m=row.Template:Clone();m.Name=id
      for _,node in ipairs(m:GetDescendants())do
       if node:IsA('BasePart')and not node:IsA('MeshPart')then node:Destroy()end
      end
      local nodes=m:GetDescendants();nodes[#nodes+1]=m
      for _,node in ipairs(nodes)do if node:IsA('MeshPart')then node.CanCollide=false;node.CanQuery=false;node.CanTouch=false;node.Anchored=true end end
      m:SetAttribute('TT_ConstructionPieceId',id);m:SetAttribute('TT_ConstructionCatalogVersion',self.Domain.CatalogVersion);m:SetAttribute('TT_ConstructionPreviewVerified',true)
      return m
     end)
     if ok and clone then clone.Parent=record.Folder;record.Models[id]=clone end
    end
   end
  end
 end
 for id,clone in pairs(record.Models)do if not want[id]then record.Models[id]=nil;clone:Destroy()end end
 return true
end
function R:HasNewReadiness(uid,a,revision)
 local r=ownedRecord(self,uid,a,revision);local p=r and self:ReadCommissionProof(uid,a,revision)
 if not p then return false end
 for _,pair in ipairs({{'PrivateTanks','PrivateTanks'},{'CompleteRooms','CompleteRooms'},{'PublicRooms','PublicRooms'},{'PublicTanks','PublicTanks'}})do
  for id in pairs(p[pair[1]])do if not r.State[pair[2]][id]then return true end end
 end
 return false
end
return R
