--!nonstrict
-- Original picture-first fish gallery and manifest. Only accepted private DTOs
-- determine ownership, discovery, values, tank fit and current voyage cargo.
-- Views never grant or speculate about inventory. Gallery cards use verified
-- static original illustrations, not per-cell model clones. Missing media is
-- explicit; undiscovered cards reveal no species-specific art or identity.
local T=if script then require(script.Parent.OverhaulUITheme) else nil
local U=if script then require(script.Parent.OverhaulUIModel) else require('./OverhaulUIModel')
local ViewRules=if script then require(script.Parent.OverhaulUICollectionViewRules) else require('./OverhaulUICollectionViewRules')
local Creatures=if script then require(game:GetService('ReplicatedStorage'):WaitForChild('SubcaptureShared'):WaitForChild('CreatureCatalog')) else require('../subcapture/CreatureCatalog')
local V={}
local P=T and T.Colors or nil
local ORDER=table.clone(Creatures.Order);table.insert(ORDER,'MIREMAW')
local EXTENDED_ORDER=table.clone(Creatures.Order);table.insert(EXTENDED_ORDER,'ZEBRAANGELFISH');table.insert(EXTENDED_ORDER,'MIREMAW')
V.SpeciesOrder=table.freeze(if Creatures.ZebraEnabled==true then EXTENDED_ORDER else ORDER);V.PageSize=12
local rank={};for i,id in ipairs(EXTENDED_ORDER)do rank[id]=i end
local LOC={Stored='Stored',Exhibited='On display',Pod='In pod',CrashEscrow='Recovering'}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<=1e12 end
local function int(n,lo,hi)return finite(n) and n%1==0 and n>=lo and n<=hi end
local function named(id)return type(id)=='string' and #id>0 and #id<=128 end
local function species(cat,id)return type(cat)=='table' and type(cat.Species)=='table' and cat.Species[id] or nil end
local function dict(v)return if type(v)=='table' then v else {} end
local function pretty(id)return if named(id) then (id:gsub('(%l)(%u)','%1 %2'):gsub('_',' ')) else '—' end
local function exact(n)return if finite(n) then U.exactNumber(n) else '—' end
function V.formatKg(n)
 if not finite(n) or n<0 then return '—' end
 local clean=string.format('%.3f',n):gsub('0+$',''):gsub('%.$','')
 return clean..' kg'
end
function V.date(n)
 -- Actual Workspace:GetServerTimeNow is Unix seconds. Old test/legacy
 -- relative clock values do not become misleading dates in Jan 1970.
 if not int(n,946684800,4102444800) then return 'Date unavailable' end
 local ok,date=pcall(function()return os.date('!*t',n)end)
 local months={'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'}
 if ok and type(date)=='table' and int(date.month,1,12) and int(date.day,1,31) and int(date.year,2000,2100)then return string.format('%02d %s %04d UTC',date.day,months[date.month],date.year)end
 return 'Date unavailable'
end
function V.indexRows(profile,cat)
 local p=dict(profile);local index=dict(p.FishIndex);local held,displayed={},{}
 local tanks=dict(dict(p.Aquarium).Tanks)
 for id,s in pairs(dict(p.Specimens))do
  if type(s)=='table' and species(cat,s.SpeciesId) and int(s.Count,1,7) then
   -- Unresolved crash escrow is conditional recovery, not current owned
   -- stock. FishIndex still retains the real lifetime discovery.
   if s.Location=='Stored'or s.Location=='Exhibited'or s.Location=='Pod'then held[s.SpeciesId]=(held[s.SpeciesId]or 0)+s.Count end
   local tank=s.TankId and tanks[s.TankId]
   if s.Location=='Exhibited' and type(tank)=='table' and cat.Occupancy.Contains(tank,id)then displayed[s.SpeciesId]=(displayed[s.SpeciesId]or 0)+s.Count end
  end
 end
 local rows,discovered,apex={},0,false
 -- Older-compatible servers with encounters disabled still render a genuine
 -- previously recorded extension discovery, with the same durable rows.
 local knownZebra=index.ZEBRAANGELFISH
 local zebraVisible=Creatures.ZebraEnabled==true or (type(knownZebra)=='table' and int(knownZebra.Count,1,1e12) and cat.SizeOrder[knownZebra.BestSize]~=nil)
 local order=if zebraVisible then EXTENDED_ORDER else ORDER
 for i,id in ipairs(order)do
  local d=species(cat,id);local e=index[id]
  if d then
   local found=type(e)=='table' and int(e.Count,1,1e12) and cat.SizeOrder[e.BestSize]~=nil
   local r={SpeciesId=id,Ordinal=i,Discovered=found,Apex=id=='MIREMAW'}
   if found then
    r.Name=d.Name;r.Rarity=d.Rarity;r.WaterType=d.Water;r.FirstAt=e.FirstAt;r.BestSize=e.BestSize;r.Lifetime=e.Count
    r.Owned=held[id] or 0;r.Displayed=displayed[id] or 0
    if r.Apex then apex=true;r.Banked=dict(p.Miremaw).RewardBanked==true or dict(p.Trophies).MiremawKeeper==true else discovered+=1 end
    local creature=Creatures.Species[id];r.Zones=creature and table.clone(creature.Zones) or {}
   end
   table.insert(rows,r)
  end
 end
 return {Rows=rows,Count=discovered,Total=#order-1,ApexDiscovered=apex,Known=type(p.FishIndex)=='table'}
end
local function rowOf(id,s,cat)
 if not named(id) or type(s)~='table' or not LOC[s.Location] then return nil end
 local d=species(cat,s.SpeciesId);if not d or not int(s.Count,1,7) or not cat.SizeOrder[s.SizeClass] then return nil end
 local best=cat.SchoolBestSize(s.SizeClass,s.Count,s.SchoolSizes);local hist=cat.SchoolHistogram(s.SizeClass,s.Count,s.SchoolSizes)
 if not best or not hist then return nil end
 local mass=if finite(s.MassGrams) and s.MassGrams>=0 then s.MassGrams/1000 elseif finite(s.MassKg) and s.MassKg>=0 then s.MassKg else nil
 return {Id=id,SpeciesId=s.SpeciesId,Name=d.Name,Rarity=d.Rarity,WaterType=d.Water,SizeClass=s.SizeClass,BestSize=best,Count=s.Count,Histogram=hist,SchoolSizes=s.SchoolSizes,MassKg=mass,Quality=if s.Quality=='Perfect' then 'Perfect' elseif s.Quality=='Secure' then 'Secure' else 'Not recorded',Location=s.Location,TankId=s.TankId,ExpeditionId=s.ExpeditionId,CapturedAt=s.CapturedAt,SaleCoins=if finite(s.SaleCoins) and s.SaleCoins>=0 then s.SaleCoins else nil,SalePreviewCoins=if int(s.SalePreviewCoins,0,1e12) then s.SalePreviewCoins else nil,EstimatedCoinsPerMin=if int(s.EstimatedCoinsPerMin,0,1e12) then s.EstimatedCoinsPerMin else nil,Sellable=s.Sellable==true and not d.Apex,Favourite=s.Favourite==true,AttractionPoints=if finite(s.AttractionPoints) then s.AttractionPoints else nil,Apex=d.Apex==true}
end
local function matches(value,filter)return not named(filter) or filter=='All' or value==filter end
function V.filtered(allRows,profile,cat,filters)
 local f=dict(filters)
 local query=if type(f.Search)=='string' then f.Search:lower():match('^%s*(.-)%s*$') else ''
 local rows={}
 for _,e in ipairs(allRows) do
  if (query=='' or string.find(e.Name:lower(),query,1,true) or string.find(e.SpeciesId:lower(),query,1,true)) and matches(e.Location,f.Location)and matches(e.WaterType,f.Water)and matches(e.Rarity,f.Rarity)and matches(e.SpeciesId,f.Species)and matches(e.TankId,f.TankId)then
   local tank=f.AcceptTankId and dict(dict(profile).Aquarium).Tanks and dict(profile.Aquarium.Tanks)[f.AcceptTankId]
   if not f.AcceptTankId or tank and e.Location=='Stored'and cat.Occupancy.CanAccept(f.AcceptTankId,tank,profile.Specimens,profile.Specimens[e.Id],cat)then table.insert(rows,e)end
  end
 end
 return rows
end
local function rowLess(a,b)
 if a.Location~=b.Location then return a.Location<b.Location end
 if a.SpeciesId~=b.SpeciesId then
  local x,y=rank[a.SpeciesId] or 99,rank[b.SpeciesId] or 99
  if x==y then return a.SpeciesId<b.SpeciesId end
  return x<y
 end
 local x,y=if finite(a.CapturedAt) then a.CapturedAt else -math.huge,if finite(b.CapturedAt) then b.CapturedAt else -math.huge
 if x~=y then return x>y end
 return a.Id<b.Id
end
-- One bounded weakly scoped ordering hint, not a cache of owner data. Every
-- row and eligibility calculation remains fresh; the complete current order
-- is checked before reuse, even if the accepted DTO was mutated in place.
local orderMemo=setmetatable({},{__mode="k"})
local MAX_MEMO_ROWS=2048
local function orderRows(rows,specs,useMemo)
 local prior=useMemo and orderMemo[specs]
 if prior and #prior==#rows then
  local byId={};for _,row in ipairs(rows)do byId[row.Id]=row end
  local ordered={};local previous=nil
  for _,id in ipairs(prior)do
   local row=byId[id]
   if not row or (previous and rowLess(row,previous))then break end
   ordered[#ordered+1]=row;previous=row
  end
  if #ordered==#rows then return ordered end
 end
 table.sort(rows,rowLess)
 if useMemo and #rows<=MAX_MEMO_ROWS then
  local ids={};for i,row in ipairs(rows)do ids[i]=row.Id end
  orderMemo=setmetatable({[specs]=ids},{__mode="k"})
 end
 return rows
end
local function candidateRows(profile,cat,filters,onlyIds,excludedSpecies,locations)
 local specs=dict(dict(profile).Specimens);local f=dict(filters)
 local rawFilter=(named(f.Location)and f.Location~='All')or (named(f.Species)and f.Species~='All')or (named(f.TankId)and f.TankId~='All')
 local rows={};local benefit=type(profile)=='table' and profile.MoneyBenefit
 for id,s in pairs(specs)do
  if type(s)~='table'or (onlyIds and not onlyIds[id])or (excludedSpecies and excludedSpecies[s.SpeciesId])or (locations and not locations[s.Location])then continue end
  -- These three fields are copied verbatim by rowOf. Reject only rows
  -- that the same final filter would discard, without normalizing them.
  if rawFilter and not(matches(s.Location,f.Location)and matches(s.SpeciesId,f.Species)and matches(s.TankId,f.TankId))then continue end
  local e=rowOf(id,s,cat);if e and benefit and benefit.Status~='Disabled' and e.SalePreviewCoins==nil then e.SaleBaseOnly=true end
  if e then rows[#rows+1]=e end
 end
 rows=orderRows(rows,specs,not rawFilter and not onlyIds and not excludedSpecies and not locations)
 return if filters then V.filtered(rows,profile,cat,filters)else rows
end
function V.specimenRows(profile,cat,filters)
 return candidateRows(profile,cat,filters)
end
function V.page(rows,page,selected)
 local pages=math.max(1,math.ceil(#rows/V.PageSize));page=if finite(page) then math.clamp(math.floor(page),1,pages) else 1
 local found=nil;for i,e in ipairs(rows)do if e.Id==selected then found=e;page=math.floor((i-1)/V.PageSize)+1;break end end
 local out={};for i=(page-1)*V.PageSize+1,math.min(page*V.PageSize,#rows)do table.insert(out,rows[i])end
 return {Items=out,Page=page,Pages=pages,Total=#rows,Selected=found and found.Id,Hero=found}
end
function V.compatible(cat,item,tankId,water)
 if type(item)~='table' or not cat then return false,'UnknownSpecimenOrTank' end
 local best=cat.SchoolBestSize(item.SizeClass,item.Count,item.SchoolSizes)
 if not best then return false,'InvalidSchool' end
 return cat.Compatible(item.SpeciesId,best,tankId,water)
end
-- Exact expedition identity is required for real deployed trips. Legacy
-- headless fixtures had no expedition id; only their all-nil records match.
function V.cargo(profile,vehicle,capture,cat)
 local p,v,c=dict(profile),dict(vehicle),dict(capture)
 if v.Phase~='Flight' and v.Phase~='Capture' then return {Active=false,Rows={}} end
 local key=if named(v.ExpeditionId) then v.ExpeditionId else tostring(v.WorldSessionId)..':'..tostring(v.Generation)..':'..tostring(v.VehicleId)
 local trip=if named(v.ExpeditionId) then v.ExpeditionId else nil
 if p.ActiveFrame~=v.FrameId or p.OwnerUserId~=v.OwnerUserId or type(p.Specimens)~='table' then return {Active=true,Ready=false,Rows={}} end
 local rows,foreign={},false;local regular,fish,mass,large,giantFish,giantMass=0,0,0,0,0,0;local missingMass=false
 for _,e in ipairs(V.specimenRows(p,cat,{Location='Pod'}))do
  if e.ExpeditionId==trip then
   table.insert(rows,e);if e.MassKg==nil then missingMass=true end
   if e.Apex then large+=1;giantFish+=e.Count;giantMass+=e.MassKg or 0 else regular+=1;fish+=e.Count;mass+=e.MassKg or 0 end
  else foreign=true end
 end
 local current=c.SessionId==key and (c.ExpeditionId==nil or c.ExpeditionId==trip) and finite(c.ServerTime)
 -- Never display another trip's aggregate when known foreign sealed rows
 -- exist, even if a prior private snapshot has not yet caught up.
 local source=if foreign then {} elseif current then c else p
 local function value(k)
  local x=source[k];if not foreign and x==nil and current then x=p[k] end
  return if finite(x) and x>=0 then x else nil
 end
 local cap,capMass,bossCap,bossCapMass=value('PodCapacity'),value('PodMassCapacityKg'),value('LargePodCapacity'),value('LargePodMassCapacityKg')
 local used,usedMass,num,boss,bossMass,bossNum=value('PodCount'),value('PodMassKg'),value('PodFishCount'),value('LargePodCount'),value('LargePodMassKg'),value('LargePodFishCount')
 local function neq(a,b)return a~=nil and math.abs(a-b)>.0006 end
 local syncing=foreign or missingMass or not used or not usedMass or not num or neq(used,regular) or neq(usedMass,mass) or neq(num,fish) or neq(boss,large) or neq(bossMass,giantMass) or neq(bossNum,giantFish)
 return {Active=true,Ready=true,Rows=rows,Syncing=syncing,PodCount=used,PodCapacity=cap,MassKg=usedMass,CapacityKg=capMass,FishCount=num,LargeCount=boss,LargeCapacity=bossCap,LargeMassKg=bossMass,LargeCapacityKg=bossCapMass,LargeFishCount=bossNum,OverLimit=source.CargoOverLimit==true}
end
-- The server apportions its capped base pool across actual exhibits. Resolve
-- the current accepted specimen by ID; a previously rendered row is not
-- authority for location, tank assignment, or its next estimated income.
function V.income(profile,item,cat)
 local a=dict(dict(profile).Aquarium)
 local rate=if int(a.CoinsPerMin,0,1e12)then a.CoinsPerMin else nil
 if not item then return {PoolCoinsPerMin=rate}end
 local current=dict(dict(profile).Specimens)[item.Id]
 if type(current)~='table'or current.SpeciesId~=item.SpeciesId then return {Status='Unavailable',Text='Income unavailable'}end
 local inc=ViewRules.Income(profile,item.Id,cat)
 inc.EstimatedCoinsPerMin=inc.PerMinute;inc.SpecimenCoinsPerSecond=inc.PerSecond
 inc.BaseAppeal=if finite(current.AttractionPoints)then current.AttractionPoints else nil
 return inc
end
function V.incomeShareText(inc,_item)
 return inc.Text or 'Income unavailable'
end
function V.poolRateText(perMinute)
 local rate=ViewRules.Rate(perMinute)
 if not rate then return 'Aquarium income updating' end
 if perMinute%60==0 then return 'Aquarium avg: '..rate.SecondsLabel end
 return 'Aquarium avg: '..rate.Text
end
-- Native layout. Use semantic dark UI palette so every label stays legible
-- when the broader interface's palette is refined. No asset IDs.
local function rgb(r,g,b)return Color3.fromRGB(r,g,b)end
local function hue(r)
 return if r=='Apex' then rgb(255,209,75) elseif r=='Rare' then rgb(222,151,255) elseif r=='Uncommon' then rgb(79,224,255) elseif r=='Common' then rgb(100,240,139) else rgb(158,190,209)
end
local function trim(o,accent,rounding,selected)
 local edge=o:FindFirstChildOfClass('UIStroke');if edge then edge.Color=rgb(3,9,17);edge.Thickness=3;edge.Transparency=0 end
 local corner=o:FindFirstChildOfClass('UICorner');if corner then corner.CornerRadius=UDim.new(0,rounding)end
 local rim=T.make('Frame',o,{Name='EnamelRim',Active=false,BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.fromOffset(3,3),Size=UDim2.new(1,-6,1,-6),ZIndex=o.ZIndex+1})
 T.round(rim,math.max(4,rounding-3));T.edge(rim,accent,if selected then 2.35 else 1.75,if selected then .02 else .16)
 return rim
end
local function card(parent,name,h,selected,accent)
 local o=T.panel(parent,name,'dark');o.Size=UDim2.new(1,-2,0,h);o.LayoutOrder=#parent:GetChildren();o.BackgroundTransparency=0;o:SetAttribute('HUDTransparency',0)
 local header=name=='IndexSummary' or name=='CollectionSummary' or name=='CargoCounters' or name=='GiantCapsule'
 local edgeTone=accent or (if name=='GiantCapsule' then hue('Apex') elseif header or selected then rgb(61,216,247) else rgb(73,147,185))
 local g=o:FindFirstChildOfClass('UIGradient')
 if g then g.Color=ColorSequence.new(if header then edgeTone:Lerp(rgb(6,20,45),.69) elseif selected then edgeTone:Lerp(rgb(8,18,38),.80) else rgb(28,57,91),rgb(8,25,46))end
 trim(o,edgeTone,13,selected or header)
 return o
end
local function label(p,name,text,size,x,y,w,h,opt)
 opt=opt or {};opt.Name=name;local o=T.label(p,text,size,opt);o.Position=UDim2.new(x or 0,opt.Offset or 12,0,y);o.Size=UDim2.new(w or 1,opt.Width or -24,0,h)
 o.TextStrokeColor3=rgb(2,8,18);o.TextStrokeTransparency=if opt.Bold then .30 else .76
 return o
end
local function simple(p,name,text,size,y,h,bold,color,wrap)
 return label(p,name,text,size,0,y,1,h,{Bold=bold,Color=color or P.White,Wrap=wrap})
end
local function button(p,name,text,on,fn,style,x,y,w,h,offset,shrink)
 local kind=style or 'dark';local b=T.button(p,name,text,kind,nil,fn);b.Object.Position=UDim2.new(x or 0,offset or 12,0,y);b.Object.Size=UDim2.new(w or 1,shrink or -24,0,h or 44);b:set(text,on,kind)
 local tone=if not on then rgb(87,119,143)elseif kind=='gold'then hue('Apex')elseif kind=='danger'then rgb(255,100,111)elseif kind=='primary'then rgb(74,243,255)else rgb(105,172,215)
 trim(b.Object,tone,11,false)
 return b.Object
end
local function note(parent,name,a,b)
 local extra=T.textExtra();local caution=name=='NoCompatibleTank' or name=='CargoLimit' or name=='EscrowReadOnly' or name=='SyncingCargo'
 local o=card(parent,name,if b then 82+extra*2 else 48+extra,false,if caution then rgb(255,173,62)else nil)
 simple(o,'Title',a,17,5,28+extra,true,if caution then P.Gold else P.White,true);if b then simple(o,'Body',b,14,30+extra,45+extra,false,P.HudMuted,true)end;return o
end
local function shell(p,name,x,y,w,h,quality,unknown,rarity)
 local f=T.make('Frame',p,{Name=name,Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BackgroundColor3=P.White,BorderSizePixel=0,ZIndex=p.ZIndex+1});T.round(f,12);T.edge(f,rgb(3,9,17),3,0)
 local tone=hue(rarity);local top=if unknown then rgb(67,92,119)else tone:Lerp(rgb(17,36,70),.43)
 local low=if unknown then rgb(19,34,58)else tone:Lerp(rgb(10,21,57),.78)
 T.gradient(f,top,low,38);trim(f,if quality=='Perfect' then hue('Apex') else tone,12,quality=='Perfect')
 return f
end
local function pictogram(p,key,x,y,w,h,color)
 if key=='Mass' then
  local f=T.make('Frame',p,{Name='MassPictogram',Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=p.ZIndex+2})
  local handle=T.make('Frame',f,{Position=UDim2.fromScale(.34,.07),Size=UDim2.fromScale(.32,.36),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=f.ZIndex+1});T.round(handle,7);T.edge(handle,rgb(3,9,17),3,0);local inner=T.make('Frame',handle,{Position=UDim2.fromScale(.15,.15),Size=UDim2.fromScale(.70,.70),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=handle.ZIndex+1});T.round(inner,6);T.edge(inner,color or P.Mint,1.5,0)
  local weight=T.make('Frame',f,{Position=UDim2.fromScale(.14,.36),Size=UDim2.fromScale(.72,.54),BackgroundColor3=P.White,BorderSizePixel=0,ZIndex=f.ZIndex+2});T.round(weight,5);T.edge(weight,rgb(3,9,17),2.3,0);T.gradient(weight,color or P.Mint,rgb(22,109,119));return f
 end
 local f=T.icon(p,key,color or P.White);f.Position=UDim2.fromOffset(x,y);f.Size=UDim2.fromOffset(w,h);return f
end
-- Seven original symbolic silhouettes, not thumbnails or 3D asset art.
-- These shapes are only used for known specimens; unknown slots always use a
-- generic question mark icon, preserving discovery reveal. Bounded native GUI
-- primitives, no asset IDs, color plus recognizable body/fin morphology.
local SymbolKinds={PEBBLEFIN='Round',DARTFIN='Forktail',BRISTLEBACK='Spiny',NEEDLEFIN='Needle',ANCHORJAW='Broadjaw',GLOWGILL='Lobed',ZEBRAANGELFISH='Diamond',MIREMAW='Leviathan'}
function V.symbolKind(id,discovered)return if discovered==true then SymbolKinds[id] or 'Unknown' else 'Unknown' end
local function speciesSymbol(f,id)
 local kind=V.symbolKind(id,true);if kind=='Unknown' then return nil end
 local root=T.make('Frame',f,{Name='FishSymbol_'..id,Active=false,Position=UDim2.fromScale(.08,.10),Size=UDim2.fromScale(.84,.76),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=f.ZIndex+3});root:SetAttribute('SymbolKind',kind)
 local function shape(name,x,y,w,h,c,r,rad,outline)
  local q=T.make('Frame',root,{Name=name,Active=false,Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(w,h),Rotation=r or 0,BackgroundColor3=c,BorderSizePixel=0,ZIndex=root.ZIndex+1});T.make('UICorner',q,{CornerRadius=UDim.new(rad or .5,0)})
  if outline~=false then T.edge(q,rgb(3,9,17),1.35,0)end;return q
 end
 local black=rgb(9,15,29);local shine=rgb(255,248,218);local teal=rgb(37,207,214)
 local function eye(x,y,size,gold)
  shape('EyeRim',x,y,size,size,if gold then rgb(255,198,67)else shine,0,.5,false)
  shape('Pupil',x+size*.36,y+size*.22,size*.50,size*.67,black,0,.5,false)
 end
 if id=='PEBBLEFIN' then
  shape('FanTail',.08,.33,.30,.34,teal,45,.23);shape('DorsalFin',.40,.18,.21,.23,teal,-24,.2)
  shape('RoundBody',.25,.23,.60,.58,rgb(249,124,42),0,.49)
  shape('CreamCheek',.53,.49,.25,.22,shine,-9,.48,false);shape('Belly',.34,.60,.36,.14,shine,0,.5,false)
  eye(.69,.35,.13)
 elseif id=='DARTFIN' then
  shape('ForkUpper',.06,.33,.27,.13,teal,-29,.19);shape('ForkLower',.06,.54,.27,.13,teal,29,.19)
  shape('DorsalFin',.43,.27,.24,.18,rgb(54,159,204),-21,.18)
  shape('SwiftBody',.24,.39,.64,.27,rgb(177,225,240),0,.49);shape('SwiftStripe',.30,.49,.41,.055,rgb(0,143,200),0,.5,false)
  shape('GoldTailTip',.045,.36,.10,.08,rgb(255,220,64),-29,.25,false);eye(.73,.43,.10)
 elseif id=='BRISTLEBACK' then
  shape('SmallTail',.08,.38,.26,.27,teal,45,.22)
  for i=1,5 do shape('DorsalSpine'..i,.32+(i-1)*.097,.13+math.abs(i-3)*.032,.10,.22,teal,(i-3)*13,.12)end
  shape('RoundSpinyBody',.26,.27,.58,.55,rgb(249,95,67),0,.47)
  shape('YellowGill',.45,.51,.17,.16,rgb(255,219,68),-13,.48,false);eye(.67,.38,.13)
 elseif id=='NEEDLEFIN' then
  shape('ForkUpper',.06,.34,.24,.11,rgb(99,98,233),-28,.20);shape('ForkLower',.06,.53,.24,.11,rgb(99,98,233),28,.20)
  shape('VioletDorsal',.36,.30,.27,.17,rgb(143,96,245),-12,.15)
  shape('LongBody',.23,.40,.56,.23,rgb(60,137,223),0,.49)
  shape('NeedleSnout',.73,.46,.22,.075,rgb(254,144,82),-4,.2);shape('VioletStripe',.28,.42,.42,.055,rgb(164,115,252),0,.5,false);eye(.67,.43,.10)
 elseif id=='ANCHORJAW' then
  shape('StoutTail',.08,.38,.27,.29,rgb(84,162,122),45,.24);shape('ArmoredBody',.25,.34,.56,.37,rgb(84,154,106),0,.45)
  shape('BroadHead',.47,.25,.40,.50,rgb(130,183,117),0,.24);shape('StoneJaw',.48,.54,.41,.22,rgb(185,185,164),-5,.24)
  shape('RockGill',.41,.28,.14,.16,rgb(154,172,141),20,.18);eye(.70,.34,.11)
 elseif id=='GLOWGILL' then
  shape('LobeTailTop',.09,.23,.26,.26,rgb(69,229,183),-20,.37);shape('LobeTailLow',.09,.55,.26,.26,rgb(69,229,183),20,.37)
  shape('LobeDorsal',.39,.17,.29,.26,rgb(115,226,196),-24,.40);shape('LobedBody',.26,.29,.60,.45,rgb(105,82,207),0,.44)
  shape('GlowBelly',.37,.56,.34,.14,rgb(203,255,225),0,.5,false)
  for i=1,3 do shape('GlowGill'..i,.45+i*.065,.46,.045,.055,rgb(96,255,206),0,.5,false)end;eye(.72,.38,.11)
 elseif id=='ZEBRAANGELFISH' then
  -- Original geometric fallback only; the verified optional portrait is
  -- rendered from the actual approved low-poly model source.
  shape('TallDorsal',.42,.04,.17,.48,rgb(212,222,224),-27,.12)
  shape('TallAnal',.41,.49,.17,.46,rgb(205,219,223),24,.12)
  shape('TailFan',.12,.32,.25,.34,rgb(44,53,65),45,.12)
  shape('DiamondBody',.37,.26,.39,.46,rgb(226,229,225),45,.13)
  for i=1,3 do shape('ZebraStripe'..i,.40+(i-1)*.095,.29+math.abs(i-2)*.027,.058,.38-math.abs(i-2)*.055,rgb(25,33,45),-9,.12,false)end
  shape('PelvicLeft',.56,.69,.035,.22,rgb(231,236,230),13,.25,false);shape('PelvicRight',.62,.66,.035,.24,rgb(231,236,230),-9,.25,false);eye(.69,.40,.10)
 elseif id=='MIREMAW' then
  shape('FanTail',.06,.25,.30,.31,rgb(40,145,134),30,.30);shape('BendA',.21,.41,.32,.34,rgb(57,117,113),14,.43);shape('BendB',.37,.36,.32,.32,rgb(46,125,105),-14,.43)
  for i=1,3 do shape('StonePlate'..i,.36+i*.09,.24,.12,.19,rgb(145,160,154),-8,.16)end
  shape('LeviathanHead',.56,.29,.32,.46,rgb(56,124,110),0,.36)
  shape('WhiskerTop',.78,.27,.16,.045,rgb(190,177,116),25,.3,false);shape('WhiskerLow',.77,.69,.16,.045,rgb(190,177,116),-25,.3,false);eye(.74,.39,.105,true)
 end
 return root
end
local function glyph(f,unknown,rarity,quality,speciesId)
 if unknown then
  local shadow=rgb(9,19,34)
  local root=T.make('Frame',f,{Name='UnknownSilhouette',BackgroundTransparency=1,Active=false,Selectable=false,Interactable=false,BorderSizePixel=0,Position=UDim2.fromScale(.14,.13),Size=UDim2.fromScale(.72,.72),ZIndex=f.ZIndex+2})
  local function silhouette(name,x,y,w,h,r)
   local o=T.make('Frame',root,{Name=name,BackgroundColor3=shadow,BorderSizePixel=0,Position=UDim2.fromScale(x,y),Size=UDim2.fromScale(w,h),Rotation=r or 0,ZIndex=root.ZIndex+1})
   T.make('UICorner',o,{CornerRadius=UDim.new(.42,0)});return o
  end
  silhouette('TailUpper',.07,.25,.30,.20,-27);silhouette('TailLower',.07,.52,.30,.20,27);silhouette('Body',.27,.27,.62,.46,0);silhouette('Fin',.47,.15,.20,.24,-20)
  local q=T.label(root,'?',math.clamp(math.floor(f.Size.Y.Offset*.34),19,34),{Bold=true,Color=P.White,X=Enum.TextXAlignment.Center,Name='Question',Z=root.ZIndex+3})
  q.Position=UDim2.fromScale(.14,.08);q.Size=UDim2.fromScale(.72,.84);q.TextStrokeColor3=rgb(3,9,17);q.TextStrokeTransparency=.1
  return
 end
 local icon=not unknown and speciesSymbol(f,speciesId) or nil
 if not icon then
  icon=T.icon(f,'Fish',if unknown then rgb(185,209,224) else P.White);icon.Position=UDim2.fromScale(.13,.10);icon.Size=UDim2.fromScale(.74,.74)
  for _,part in ipairs(icon:GetDescendants())do
   if part:IsA('Frame')and part:GetAttribute('TintRole')=='Primary'and (part.Size.X.Scale>=.13 or part.Size.Y.Scale>=.18)then
    local rim=part:FindFirstChildOfClass('UIStroke');if not rim then rim=T.edge(part,rgb(3,9,17),1.6,0)else rim.Color=rgb(3,9,17);rim.Thickness=1.65;rim.Transparency=.01 end
   end
  end
 end
 if quality=='Perfect' then
  local badge=T.make('Frame',f,{Name='PerfectQualitySeal',Active=false,Position=UDim2.fromScale(.64,.63),Size=UDim2.fromScale(.33,.33),BackgroundColor3=rgb(124,66,10),BorderSizePixel=0,ZIndex=f.ZIndex+4});T.round(badge,8);T.edge(badge,rgb(5,12,19),2,0);T.gradient(badge,hue('Apex'),rgb(165,83,9));local a=T.icon(badge,'Award',P.Gold);a.Position=UDim2.fromScale(.05,.05);a.Size=UDim2.fromScale(.90,.90)
 end
end
-- Exact artist-approved canonical mesh root only. The current rejected
-- drafts and ordinary field QA placeholders don't carry this approval.
function V.approvedTemplate(s,id)
 local d=Creatures.Get(id);if not d then return nil end
 local actions=dict(s.Actions);local get=actions.getApprovedCreatureTemplate or actions.getCreatureTemplate
 if type(get)~='function' then return nil end
 local ok,template=pcall(get,id)
 if not ok or not template then return nil end
 local good,result=pcall(function()
  if template.Name~=d.Model or template:GetAttribute('TT_CollectionArtApproved')~=true or template.Archivable==false or not (template:IsA('Model') or template:IsA('MeshPart'))then return nil end
  local mesh=template:IsA('MeshPart')and template or template:FindFirstChildWhichIsA('MeshPart',true)
  local bone=template:FindFirstChildWhichIsA('Bone',true)
  if not mesh or not bone then return nil end
  -- Approved import must have a real nonzero mesh reference, never a QA proxy.
  local ref=mesh.MeshId
  if type(ref)~='string' or not ref:match('^rbxassetid://[1-9]%d*$') then return nil end
  return template
 end)
 return if good then result else nil
end
-- Only the exact canonical species illustration, verified at the import
-- boundary, can populate a card. No hardcoded IDs or fallback asset guesses.
function V.imageRef(s,id)
 if not Creatures.Get(id)then return nil end
 local get=dict(s.Actions).getCreatureImage
 if type(get)~='function'then return nil end
 local ok,result=pcall(function()
  local o=get(id)
  if not o or o.Name~=id or o:GetAttribute('TT_VerifiedCollectionPreview')~=true then return nil end
  local ref=if o:IsA('ImageLabel')or o:IsA('ImageButton')then o.Image elseif o:IsA('Decal')then o.Texture else nil
  return if type(ref)=='string'and ref:match('^rbxassetid://[1-9]%d*$')then ref else nil
 end)
 return if ok then result else nil
end
local function imageArt(s,f,item)
 local id=item.SpeciesId;local ref=V.imageRef(s,id)
 if not ref then return false end
 local art=T.make('ImageLabel',f,{Name='CollectionImage_'..id,Image=ref,Active=false,Selectable=false,Interactable=false,BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.fromOffset(3,3),Size=UDim2.new(1,-6,1,-6),ScaleType=Enum.ScaleType.Fit,ZIndex=f.ZIndex+2})
 T.round(art,7)
 return true
end
local function pendingArt(f)
 local mark=T.label(f,'ART PENDING',10,{Bold=true,Color=rgb(208,231,240),X=Enum.TextXAlignment.Center,Name='ArtPending',Z=f.ZIndex+5})
 mark.Position=UDim2.new(0,4,1,-17);mark.Size=UDim2.new(1,-8,0,14)
end
local function heroArt(s,p,item,x,y,w,h)
 local f=shell(p,'SelectedSpecimenHero',x,y,w,h,item.Quality,false,item.Rarity)
 local template=V.approvedTemplate(s,item.SpeciesId)
 if template then
  local viewport=T.make('ViewportFrame',f,{Name='ApprovedSpecimenPreview',BackgroundTransparency=1,Size=UDim2.fromScale(1,1),Ambient=Color3.fromRGB(130,173,190),LightColor=P.HudText,LightDirection=Vector3.new(-.5,-.9,-.65),ZIndex=f.ZIndex+1})
  local ok=pcall(function()
   local world=T.make('WorldModel',viewport,{Name='SpecimenWorld'});local clone=assert(template:Clone())
   if clone:IsA('MeshPart')then local container=T.make('Model',nil,{Name='SpecimenPreview'});clone.Parent=container;clone=container end
   local parts=0
   for _,obj in ipairs(clone:GetDescendants())do
    if obj:IsA('Script')or obj:IsA('LocalScript')or obj:IsA('ModuleScript')or obj:IsA('Sound')or obj:IsA('ParticleEmitter')or obj:IsA('Trail')or obj:IsA('Beam')then obj:Destroy()
    elseif obj:IsA('BasePart')then parts+=1;obj.Anchored=true;obj.CanCollide=false;obj.CanTouch=false;obj.CanQuery=false;obj.CastShadow=false end
   end
   assert(parts>0 and parts<=24,'Preview geometry outside budget')
   local cf,bounds=clone:GetBoundingBox();local radius=math.max(bounds.X,bounds.Y,bounds.Z);assert(finite(radius)and radius>0 and radius<=128,'Invalid preview bounds')
   clone:PivotTo(CFrame.new(-cf.Position)*clone:GetPivot());clone.Parent=world;local cam=T.make('Camera',viewport,{FieldOfView=34});cam.CFrame=CFrame.lookAt(Vector3.new(radius*.10,radius*.17,radius*2.03),Vector3.zero);viewport.CurrentCamera=cam
  end)
  if ok then return f end;viewport:Destroy()
 end
 if not imageArt(s,f,item) then glyph(f,false,item.Rarity,item.Quality,item.SpeciesId);pendingArt(f)end;return f
end
local function flags(s)
 return table.concat({tostring(s.Model.Goal),tostring(s.IndexSelectedSpecies),tostring(s.IndexFilter),tostring(s.AnimalFilter),tostring(s.AnimalTankFilter),tostring(s.AnimalAcceptTank),tostring(s.AnimalWater),tostring(s.AnimalRarity),tostring(s.AnimalSpecies),tostring(s.AnimalFilterMenu),tostring(s.AnimalPage),tostring(s.Model.SelectedSpecimen),tostring(s.SaleConfirm),tostring(s.ShowFullAnimals)},'|')
end
local function redraw(s,fn,toTop)
 return function()local old=flags(s);fn();if old~=flags(s)then s:uiCue('UI.Select');s:refreshModal();if toTop and s.Body then s.Body.CanvasPosition=Vector2.zero end end end
end
local function realOwner(s,action,payload)
 return s.Model.Pending==nil and type(s.Actions.owner)=='function' and s.Model:canOwnerAction(action,payload)
end
local function collectionScope(s)
 local p=s.Model.Private;local c=s.Model.Context
 return {OwnerUserId=s.Model.UserId,Generation=p and p.Generation,PlotId=p and p.PlotId,Mode=s.Model:mode(),OwnPlot=c.OwnPlot==true,NearTankId=c.NearTankId,Busy=s.Model.Pending~=nil}
end
local function tankContext(s,item)
 return ViewRules.TankContext(s.Model.Private,item.Id,collectionScope(s),s.Catalog)
end
local function permitted(s,item,action,payload)
 local current=rowOf(item.Id,dict(dict(s.Model.Private).Specimens)[item.Id],s.Catalog)
 if not current or current.SpeciesId~=item.SpeciesId or current.Location=='Pod' or current.Location=='CrashEscrow' or not realOwner(s,action,payload)then return false end
 local context=tankContext(s,current)
 if context.Status=='ReadOnly'or context.Status=='Busy'or context.Status=='Updating'or context.Status=='Unavailable'then return false end
 if action=='Exhibit' then return context.ExhibitHereTankId==payload.TankId
 elseif action=='Store' or action=='Feature'then return current.Location=='Exhibited'and context.ManageHere==true
 elseif action=='Sell'then return current.Sellable and current.SaleCoins==item.SaleCoins and current.SalePreviewCoins==item.SalePreviewCoins and payload.Confirm==true
 elseif action=='FavouriteSpecimen'then return type(payload.Favourite)=='boolean' and current.Favourite~=payload.Favourite end
 return false
end
local function action(s,item,kind,extra)
 local p={SpecimenId=item.Id};for k,v in pairs(extra or {})do p[k]=v end
 local session=s.Model.SessionId;local private=s.Model.Private;local generation=private and private.Generation;local plot=private and private.PlotId
 return permitted(s,item,kind,p),function()
  local current=s.Model.Private
  if kind=='Sell'and(s.SaleConfirm~=item.Id or s.Model.SelectedSpecimen~=item.Id)then return end
  if current and s.Model.SessionId==session and current.Generation==generation and current.PlotId==plot and permitted(s,item,kind,p)then s:owner(kind,p)end
 end
end
local function guideTank(s,item,tankId)
 local private=s.Model.Private;local session=s.Model.SessionId
 local gen,plot=private and private.Generation,private and private.PlotId
 return function()
  local p=s.Model.Private
  if not p or p.Generation~=gen or p.PlotId~=plot or s.Model.SessionId~=session
   or s.Model.SelectedSpecimen~=item.Id or tankContext(s,item).GuideTankId~=tankId
   or type(s.guideCollectionTank)~='function'then return end
  s:guideCollectionTank(tankId)
 end
end
local function ensureScope(s)
 local p=s.Model.Private;local scope=tostring(s.Model.SessionId)..'/'..tostring(p and p.Generation)..'/'..tostring(p and p.PlotId)
 if s.CollectionScope and s.CollectionScope~=scope then
  s.IndexSelectedSpecies=nil;s.IndexFilter='All';s.IndexGalleryScroll=nil;s.AnimalGalleryScroll=nil;s.AnimalFilter='All';s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil;s.AnimalWater='All';s.AnimalRarity='All';s.AnimalSpecies='All';s.AnimalFilterMenu=nil;s.AnimalSearch=nil;s.AnimalPage=1;s.ShowFullAnimals=false;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil
 end
 s.CollectionScope=scope
end
local function speciesSummary(row)
 return tostring(row.Rarity)..'  ·  '..tostring(row.WaterType)
end
local function habitat(row)
 local names={};for _,id in ipairs(row.Zones or {})do table.insert(names,pretty(id))end;return table.concat(names,' / ')
end
-- Pixel-aware, vertically scrolling visual rows. The shared Body supplies
-- safe width, UIPadding and keyboard/gamepad selection; each complete tile
-- is one >=44px touch target. No dynamic model clones in these galleries.
function V.galleryLayout(width,height,extra,maxColumns)
 local usable=math.max(104,math.floor(width)-16);local gap=8
 local columns=math.clamp(math.floor((usable+gap)/142),2,maxColumns or 5)
 local cell=math.floor((usable-gap*(columns-1))/columns)
 local art=math.clamp(math.floor(cell*.62),68,134)
 if height<=245 then art=math.min(art,78)end
 return {Columns=columns,CellWidth=cell,ArtHeight=art,CellHeight=art+48+(extra or 0)*2,Gap=gap}
end
local function galleryRows(body,items,prefix,draw)
 local layout=V.galleryLayout(body.Size.X.Offset,body.Size.Y.Offset,T.textExtra(),if prefix=='IndexGallery'then 4 else 5)
 local row=nil
 for i,item in ipairs(items)do
  local col=(i-1)%layout.Columns
  if col==0 then
   row=T.make('Frame',body,{Name=prefix..'Row_'..i,Size=UDim2.new(1,-2,0,layout.CellHeight),BackgroundTransparency=1,BorderSizePixel=0,LayoutOrder=#body:GetChildren(),ZIndex=2})
  end
  draw(row,item,layout,col)
 end
 return layout
end
local function openGallery(s,field,fn)
 return function()
  if s.Body then s[field]=s.Body.CanvasPosition end
  redraw(s,fn,true)()
 end
end
local function closeGallery(s,field,fn)
 return function()
  local pos=s[field];s[field]=nil;redraw(s,fn,true)()
  if pos and s.Body then s.Body.CanvasPosition=pos end
 end
end
local function galleryTile(s,row,name,item,layout,col,actionName,callback,caught,public)
 local known=item.Discovered~=false
 local tone=if known then hue(item.Rarity)else rgb(106,139,171)
 local tile=T.panel(row,name,'dark');tile.Position=UDim2.fromOffset(col*(layout.CellWidth+layout.Gap),0);tile.Size=UDim2.fromOffset(layout.CellWidth,layout.CellHeight);tile.ZIndex=3;tile.BackgroundTransparency=0;tile:SetAttribute('HUDTransparency',0)
 local g=tile:FindFirstChildOfClass('UIGradient');if g then g.Color=ColorSequence.new(tone:Lerp(rgb(15,43,74),.70),rgb(9,24,43))end
 trim(tile,tone,11,false)
 local frame=shell(tile,if known then 'CollectionArtwork_'..item.SpeciesId else 'UnknownArtwork',5,5,layout.CellWidth-10,layout.ArtHeight,item.Quality,not known,item.Rarity)
 if not known then glyph(frame,true,nil,nil,nil)
 elseif not imageArt(s,frame,item)then glyph(frame,false,item.Rarity,item.Quality,item.SpeciesId);pendingArt(frame)end
 local count=if caught then item.Owned else item.Count
 if known and finite(count)and count>1 then
  local qty=T.make('Frame',frame,{Name='QuantityBadge',Position=UDim2.fromOffset(5,5),Size=UDim2.fromOffset(44,21),BackgroundColor3=rgb(8,28,44),BorderSizePixel=0,ZIndex=frame.ZIndex+7});T.round(qty,6);T.edge(qty,tone,1.8,0)
  local text=T.label(qty,'×'..exact(count),12,{Bold=true,X=Enum.TextXAlignment.Center,Color=P.White});text.Size=UDim2.fromScale(1,1)
 end
 local status=if not known then 'Undiscovered' elseif public then (if item.Featured then 'Featured'else 'On display')elseif caught then (if item.Displayed>0 then 'On display'elseif item.Owned>0 then 'Owned'else 'Recorded') else LOC[item.Location]or 'Unknown'
 local title=if known then item.Name..(if item.Favourite then ' ★' else '') else '???'
 local extra=T.textExtra()
 label(tile,'Name',title,if layout.CellWidth<126 then 14 else 16,0,layout.ArtHeight+6,1,21+extra,{Bold=true,Color=P.HudText,Offset=5,Width=-10,X=Enum.TextXAlignment.Center})
 local meta=if public then (if item.Featured then 'Featured · 'else '')..(pretty(item.TankId):gsub('^Tank ','')) elseif known then item.Rarity..' · '..status else status
 if known and not caught and not public and item.Location=='Exhibited' then
  local inc=V.income(s.Model.Private,item,s.Catalog)
  if inc.Displayed and inc.Badge and layout.CellWidth>=106 then
   -- Preserve the approved picture grid; only actual displayed entries
   -- have an estimate badge. Exact minute/seconds and school total in detail.
   local badge=T.make('Frame',frame,{Name='IncomeEstimateBadge',Position=UDim2.new(1,-91,1,-25),Size=UDim2.fromOffset(86,20),BackgroundColor3=rgb(8,28,44),BorderSizePixel=0,ZIndex=frame.ZIndex+7});T.round(badge,6);T.edge(badge,P.Mint,1.5,.05)
   local txt=T.label(badge,inc.Badge,11,{Name='IncomeEstimate',Bold=true,X=Enum.TextXAlignment.Center,Color=P.Mint});txt.Size=UDim2.fromScale(1,1)
  end
 end
 label(tile,'Status',meta,if layout.CellWidth<126 then 11 else 12,0,layout.ArtHeight+27+extra,1,17+extra,{Color=tone,Offset=4,Width=-8,X=Enum.TextXAlignment.Center})
 if callback then
  -- Transparent full-tile activation; pictures, labels and decorative strokes
  -- remain visual-only. A keyboard/gamepad focus gains a visible gold border.
  local hit=T.make('TextButton',tile,{Name=actionName,Text='',AutoButtonColor=false,Active=true,Selectable=true,Interactable=true,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),ZIndex=tile.ZIndex+20})
  T.round(hit,11);local focus=T.edge(hit,P.Gold,3,1)
  hit.SelectionGained:Connect(function()focus.Transparency=0 end);hit.SelectionLost:Connect(function()focus.Transparency=1 end)
  hit.Activated:Connect(callback)
 end
 return tile
end
local function columns(width)
 return if width>=690 then 4 elseif width>=520 then 3 elseif width>=310 then 2 else 1
end
local function rowHeight(items,width,extra)
 return math.ceil(#items/columns(width))*(50+extra)
end
local function actionsRow(p,items,width,y,extra)
 local max=columns(width)
 for start=1,#items,max do
  local count=math.min(max,#items-start+1);local step=1/count
  local top=y+math.floor((start-1)/max)*(50+extra)
  for i=1,count do
   local a=items[start+i-1]
   button(p,a.Name,a.Text,a.On,a.Fn,a.Style,(i-1)*step,top,step,44+extra,if i==1 then 12 else 4,if count==1 then -24 elseif i==1 or i==count then -16 else -8)
  end
 end
end
local function heroFacts(p,item,body,top,extra,fields)
 local width=body.Size.X.Offset;local wide=width>=520
 local artW=if wide then math.clamp(math.floor((width-30)*.33),136,300)else 80
 local total=0;for _,field in ipairs(fields)do total+=field.Height+extra end
 local artH=if wide then math.min(total,math.floor(artW*.74)+12)else 80
 heroArt(item.View,p,item.Fish,12,top,artW,artH)
 if wide then
  local x=artW+25;local y=top
  for _,field in ipairs(fields)do
   label(p,field.Name,field.Text,field.Size,0,y,1,field.Height+extra,{Bold=field.Bold,Color=field.Color,Offset=x,Width=-x-12,Wrap=true})
   y+=field.Height+extra
  end
  return math.max(artH,total)
 end
 local y=top;local x=104
 for i,field in ipairs(fields)do
  if i<=2 then
   label(p,field.Name,field.Text,field.Size,0,y,1,field.Height+extra,{Bold=field.Bold,Color=field.Color,Offset=x,Width=-x-12,Wrap=true})
   y+=field.Height+extra
  else
   if i==3 then y=math.max(y,top+86)end
   simple(p,field.Name,field.Text,field.Size,y,field.Height+extra,field.Bold,field.Color,true);y+=field.Height+extra
  end
 end
 return y-top
end
local function factsHeight(body,extra,fields)
 local total=0
 for _,field in ipairs(fields)do total+=field.Height+extra end
 if body.Size.X.Offset>=520 then return total end
 if #fields<=2 then return math.max(86,total)end
 local first=fields[1].Height+fields[2].Height+extra*2
 return math.max(86,first)+total-first
end
local function fact(name,text,size,height,bold,color)
 return {Name=name,Text=text,Size=size,Height=height,Bold=bold,Color=color}
end
-- CanAccept's canonical compatibility/capacity failures below depend on
-- species, histogram, water, and existing wet cells, not on the new ID.
-- Scope these negatives to one local showcase trial; any accepted placement
-- clears that tank's negatives. Never reuse ownership/assignment failures.
local shapeRejection={ApexOnly=true,ApexTankRequired=true,IncompatibleWater=true,DeepSpeciesRequired=true,LargerTankRequired=true,TankFull=true,TankLayoutFull=true}
local function trialShape(entry,raw,ids)
 if type(raw)~='table'or raw.Id~=entry.Id or type(ids)~='table'or table.find(ids,entry.Id)then return nil end
 local h=entry.Histogram
 if type(h)~='table'or not int(h[1],0,7)or not int(h[2],0,7)or not int(h[3],0,7)then return nil end
 return entry.SpeciesId..':'..h[1]..'/'..h[2]..'/'..h[3]
end
function V.showcase(p,cat)
 local a=p.Aquarium
 local out={Count=0,Species=0,Capacity=0}
 local seen={}
 for id,tank in pairs(a.Tanks or {})do
  local plan=cat.Occupancy.Plan(id,tank,p.Specimens,cat)
  if not plan then continue end
  out.Capacity+=plan.Capacity
  for _,key in ipairs(cat.Occupancy.ReadIds(tank) or {})do
   local fish=p.Specimens[key]
   if not fish or fish.Location~='Exhibited' or fish.TankId~=id then continue end
   local row=rowOf(key,fish,cat)
   if not row then continue end
   out.Count+=row.Count
   if not seen[row.SpeciesId] then seen[row.SpeciesId]=true;out.Species+=1 end
   if key==a.FeaturedSpecimenId then out.Feature=row end
  end
 end
 -- Offer a collection challenge only with a concrete packing of owned fish.
 -- Trial tanks are local copies and never used to submit an action.
 out.Theme=out.Species>=3
 if not out.Theme and out.Capacity>=3 then
  local trials={};local possible=out.Species
  for _,entry in ipairs(candidateRows(p,cat,{Location='Stored'},nil,seen))do
   if seen[entry.SpeciesId] then continue end
   for id,tank in pairs(a.Tanks)do
    local trial=trials[id]
    if not trial then
     local copy=table.clone(tank);trial={Tank=copy,Ids=cat.Occupancy.ReadIds(copy),Rejected={}};trials[id]=trial
    end
    local raw=p.Specimens[entry.Id];local key=trialShape(entry,raw,trial.Ids)
    if key and trial.Rejected[key]then continue end
    local fits,why=cat.Occupancy.CanAccept(id,trial.Tank,p.Specimens,raw,cat)
    if fits then
     local ids=cat.Occupancy.ReadIds(trial.Tank)
     if ids then table.insert(ids,entry.Id)
      if cat.Occupancy.WriteIds(trial.Tank,ids) then
       trial.Ids=ids;trial.Rejected={};seen[entry.SpeciesId]=true;possible+=1;break
      end
     end
    elseif key and shapeRejection[why]then trial.Rejected[key]=true end
   end
   if possible>=3 then out.Theme=true;break end
  end
 end
 return out
end
function V.index(s,body)
 ensureScope(s)
 local model=V.indexRows(s.Model.Private,s.Catalog);local extra=T.textExtra()
 if not model.Known then note(body,'IndexLoading','Discovery log loading','Your permanent records will appear here.');return end
 local goal=s.Model.Goal
 if goal then
  note(body,'TrackedGoal',if goal.Done then 'Goal complete · choose another' else 'My expedition',goal.Action)
  local bar=card(body,'GoalControls',52)
  button(bar,'Untrack','UNTRACK',true,redraw(s,function()s.Model.Goal=nil end,true),'dark',0,4,1,44)
 end
 local selected=nil;for _,r in ipairs(model.Rows)do if r.Discovered and r.SpeciesId==s.IndexSelectedSpecies then selected=r;break end end
 if not selected then s.IndexSelectedSpecies=nil end
 if selected then
  local item=selected;local narrow=body.Size.X.Offset<520;local fields={
   fact('Name',item.Name,24,if narrow then 46 else 31,true,P.HudText),
   fact('Rank',speciesSummary(item),15,if narrow then 43 else 27,true,hue(item.Rarity)),
   fact('Lifetime','Lifetime: '..exact(item.Lifetime)..' caught',17,28,true,P.HudText),
   fact('Best','Best size: '..item.BestSize,15,25,true,P.HudText),
   fact('OwnerCounts',exact(item.Owned)..' owned · '..exact(item.Displayed)..' displayed',15,28,false,P.Mint),
  }
  local acts={{Name='CloseDiscovery',Text='‹ BACK TO INDEX',On=true,Fn=closeGallery(s,'IndexGalleryScroll',function()s.IndexSelectedSpecies=nil end),Style='dark'}}
  local top=8+rowHeight(acts,body.Size.X.Offset,extra)+3
  local detail=card(body,'DiscoveryDetail',top+factsHeight(body,extra,fields)+12,true,hue(item.Rarity))
  actionsRow(detail,acts,body.Size.X.Offset,8,extra);heroFacts(detail,{View=s,Fish=item},body,top,extra,fields)
  if type(s.Model.track)=='function' and (item.SpeciesId~='ZEBRAANGELFISH' or Creatures.ZebraEnabled) then
   local function track(kind,text)
    local bar=card(body,'Track'..kind,52)
    button(bar,'Choose'..kind,text,true,redraw(s,function()s.Model:track(kind,item.SpeciesId)end,true),'primary',0,4,1,44)
   end
   if item.Displayed==0 then track('Display','TRACK DISPLAY') end
   if s.Catalog.SizeOrder[item.BestSize]<s.Catalog.SizeOrder.Large then track('Record','TRACK BIGGER CATCH') end
  end
  local record=card(body,'DiscoveryRecord',85+extra*2,false,hue(item.Rarity))
  if s.DiscoveryPulse==item.SpeciesId then
   s.DiscoveryPulse=nil
   T.pop(record,'receipt',T.reduced(s.Player,s.Settings))
  end
  simple(record,'Discovery','First recorded: '..V.date(item.FirstAt),14,6,29+extra,false,P.HudMuted,true)
  simple(record,'Habitat',if item.Apex and item.Banked then 'Miremaw Keeper · trophy banked' else 'Habitat: '..habitat(item),15,37+extra,38+extra,true,P.HudText,true)
  return
 end
 local wide=body.Size.X.Offset>=520;local top=card(body,'IndexSummary',if wide then 60+extra else 108+extra*2)
 label(top,'Completion',model.Count..' / '..model.Total..' species',21,0,3,if wide then .48 else 1,27+extra,{Bold=true,Color=P.HudText})
 local b=T.bar(top,'DiscoveryProgress',P.Cyan,7);b.Object.Position=UDim2.fromOffset(12,33+extra);b.Object.Size=UDim2.new(if wide then .45 else 1,-24,0,7);b:set(model.Total>0 and model.Count/model.Total or 0)
 label(top,'Apex','Apex: '..(if model.ApexDiscovered then 'recorded' else 'undiscovered'),12,0,41+extra,if wide then .48 else 1,18,{Color=P.HudMuted})
 local menu=s.IndexFilter or 'All';local pos=if wide then .49 else 0;local w=if wide then .25 else .5;local y=if wide then 8 else 61+extra
 for i,key in ipairs({'All','Found'})do button(top,'IndexFilter_'..key,if key=='All'then 'ALL FISH'else 'DISCOVERED',true,redraw(s,function()s.IndexFilter=key end,true),if menu==key then 'primary'else 'dark',pos+(i-1)*w,y,w,44,if i==1 then 8 else 3,-12)end
 local shown={};for _,r in ipairs(model.Rows)do if menu~='Found'or r.Discovered then table.insert(shown,r)end end
 galleryRows(body,shown,'IndexGallery',function(row,r,layout,col)
  local cb=if r.Discovered then openGallery(s,'IndexGalleryScroll',function()s.IndexSelectedSpecies=r.SpeciesId end)else nil
  galleryTile(s,row,if r.Discovered then 'Discovery_'..r.SpeciesId else 'Undiscovered_'..r.Ordinal,r,layout,col,'InspectDiscovery',cb,true)
 end)
 if #shown==0 then note(body,'NoDiscoveries','No fish discovered yet','Secure your first fish to reveal its record.')end
end
local function locName(e)return LOC[e.Location] or 'Unknown' end
local function titleName(e)return e.Name..(if e.Count>1 then ' ×'..e.Count else '') end
local function sizeText(e)return if e.Count>1 then 'Best '..e.BestSize else e.SizeClass end
local function sizeBreakdown(e)
 local h=e.Histogram;return if e.Count>1 and h then string.format('%d small · %d standard · %d large',h[1],h[2],h[3]) else e.SizeClass..' specimen'
end
local function priceText(e)
 if e.Location=='Pod'then return 'Bank before selling'end
 if e.Location=='CrashEscrow'then return 'Recover first'end
 if not e.Sellable or e.SaleCoins==nil then return 'Not for sale'end
 if e.SalePreviewCoins~=nil then return 'Sale: '..U.exactCoins(e.SalePreviewCoins)..' Coins'..(if e.SalePreviewCoins>e.SaleCoins then ' (2×)'else '')end
 return (if e.SaleBaseOnly then 'Base sale: 'else 'Sale: ')..U.exactCoins(e.SaleCoins)..' Coins'
end
local function summaryCard(s,parent,item,actions)
 local extra=T.textExtra();local o=card(parent,item.Id,if actions then 154+extra*3 else 93+extra*2,s.Model.SelectedSpecimen==item.Id,hue(item.Rarity))
 local f=shell(o,'SpecimenGlyph',10,10,56,56,item.Quality,false,item.Rarity);glyph(f,false,item.Rarity,item.Quality,item.SpeciesId)
 label(o,'Name',titleName(item)..(item.Favourite and ' ★' or ''),18,0,3,1,29+extra,{Bold=true,Color=P.HudText,Offset=78,Width=-90})
 label(o,'Identity',item.Rarity..' · '..item.WaterType..' · '..sizeText(item),13,0,29+extra,1,28+extra,{Bold=true,Color=hue(item.Rarity),Offset=78,Width=-90,Wrap=true})
 local inc=V.income(s.Model.Private,item,s.Catalog)
 local status=if inc.Displayed then inc.CompactText or 'Income updating' elseif item.Location=='Exhibited'then 'Display updating'else locName(item)..' · no income'
 label(o,'Status',status..'\n'..V.formatKg(item.MassKg)..' · '..item.Quality,13,0,54+extra*2,1,34,{Color=P.HudMuted,Offset=78,Width=-90,Wrap=true})
 if actions then
  if item.Sellable and item.SaleCoins then pictogram(o,'Coin',78,84+extra*2,20,20,P.Gold)end
  label(o,'Value',priceText(item),14,0,83+extra*2,1,24+extra,{Bold=true,Color=P.Gold,Offset=if item.Sellable and item.SaleCoins then 101 else 78,Width=if item.Sellable and item.SaleCoins then -113 else -90,Wrap=true})
  local selected=s.Model.SelectedSpecimen==item.Id
  button(o,'Details',if selected then 'CLOSE DETAILS' else 'INSPECT',true,redraw(s,function()s.Model.SelectedSpecimen=if selected then nil else item.Id;s.SaleConfirm=nil end,true),if selected then 'dark'else 'primary',0,109+extra*3,1,44)
 end
 return o
end
local function filterModel(s)return {Location=s.AnimalFilter,Water=s.AnimalWater,Rarity=s.AnimalRarity,Species=s.AnimalSpecies,TankId=s.AnimalTankFilter,AcceptTankId=s.AnimalAcceptTank}end
local function resetPage(s)s.AnimalPage=1;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end
local function choiceRow(s,parent,key,labelText,values)
 local extra=T.textExtra();local n=#values;local rows=math.ceil(n/2);local f=card(parent,'Filter_'..key,34+extra+rows*(48+extra))
 simple(f,'FilterTitle',labelText,14,2,28+extra,true,P.HudText)
 for i,v in ipairs(values)do local col=(i-1)%2;local ri=math.floor((i-1)/2);local sel=(s[key]or 'All')==v.Value
  button(f,'Option_'..i,v.Label,true,redraw(s,function()s[key]=v.Value;s.AnimalFilterMenu=nil;resetPage(s)end,true),if sel then 'primary'else 'dark',col*.5,32+extra+ri*(48+extra),.5,44+extra,if col==0 then 10 else 3,-13)
 end
end
local function renderFilters(s,body,allRows)
 local extra=T.textExtra();local wide=body.Size.X.Offset>=520;local p=card(body,'CollectionFilters',if wide then 55+extra else 110+extra*2);local compact=body.Size.X.Offset<=300
 local function narrowText(b,size)local l=b:FindFirstChild('ButtonText');if l then l.TextSize=size;l.Position=UDim2.fromOffset(2,3);l.Size=UDim2.new(1,-4,1,-6)end end
 local locations={{'All','ALL'},{'Stored','STORE'},{'Exhibited','TANKS'},{'Pod','PODS'}}
 local current=s.AnimalFilter or 'All';local step=if wide then 1/7 else .25
 for i,o in ipairs(locations)do local id,text=table.unpack(o);local b=button(p,'Location_'..id,text,true,redraw(s,function()s.AnimalFilter=id;s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil;resetPage(s)end,true),if current==id then 'primary'else 'dark',(i-1)*step,7,step,44+extra,if i==1 then 9 else 3,-10);narrowText(b,if compact then 11 else 12) end
 local function field(key,caption)
  local v=s[key];if not named(v)or v=='All'then return caption end
  local d=key=='AnimalSpecies' and species(s.Catalog,v);return if d then d.Name else v
 end
 for i,c in ipairs({{'AnimalWater','Water'},{'AnimalRarity','Rarity'},{'AnimalSpecies','Species'}})do
  local key,caption=table.unpack(c);local b=button(p,'FilterMenu_'..key,field(key,caption)..(if compact then ''else ' ▾'),true,redraw(s,function()s.AnimalFilterMenu=if s.AnimalFilterMenu==key then nil else key end,false),if s.AnimalFilterMenu==key then 'primary'else 'dark',if wide then (i+3)/7 else (i-1)/3,if wide then 7 else 56+extra,if wide then 1/7 else 1/3,44+extra,if not wide and i==1 then 9 else 3,-10);if compact or wide then narrowText(b,12)end
 end
 local values={{Value='All',Label='All'}}
 local fieldKey=s.AnimalFilterMenu
 if fieldKey=='AnimalWater'then
  for _,v in ipairs({'Freshwater','Saltwater'})do table.insert(values,{Value=v,Label=v})end
  choiceRow(s,body,fieldKey,'WATER TYPE',values)
 elseif fieldKey=='AnimalRarity'then
  for _,v in ipairs({'Common','Uncommon','Rare','Apex'})do table.insert(values,{Value=v,Label=v})end
  choiceRow(s,body,fieldKey,'RARITY',values)
 elseif fieldKey=='AnimalSpecies'then
  local owned={};for _,e in ipairs(allRows)do owned[e.SpeciesId]=true end
  for _,id in ipairs(EXTENDED_ORDER)do if owned[id] then table.insert(values,{Value=id,Label=species(s.Catalog,id).Name})end end
  choiceRow(s,body,fieldKey,'OWNED SPECIES',values)
 end
end
local function resetIfStale(s,allRows)
 if s.AnimalSpecies and s.AnimalSpecies~='All' then
  local found=false;for _,e in ipairs(allRows)do if e.SpeciesId==s.AnimalSpecies then found=true;break end end
  if not found then s.AnimalSpecies='All';resetPage(s)end
 end
end
local tankReason={
 LargerTankRequired='This tank is too small for the largest fish.',
 IncompatibleWater='This tank has different water.',
 TankOccupied='This tank is occupied.',TankFull='This tank is full.',TankLayoutFull='Not enough clear space for this size.',
 DeepSpeciesRequired='This tank is for deep-water species.',
 ApexOnly='This tank is for the giant exhibit.',
 ApexTankRequired='This fish needs the giant exhibit.',
 TankUnavailable='This tank is not available.',
}
local function inspect(s,body,e)
 local extra=T.textExtra();local width=body.Size.X.Offset;local ctx=tankContext(s,e)
 local income=V.income(s.Model.Private,e,s.Catalog);local a=dict(s.Model.Private.Aquarium)
 local preview=ViewRules.DisplayPreview(s.Model.Private,e.Id,ctx,s.Catalog)
 local function act(name,text,on,fn,style)return {Name=name,Text=text,On=on==true,Fn=fn,Style=style or 'dark'}end
 local primary={act('CloseSpecimen','‹ COLLECTION',true,closeGallery(s,'AnimalGalleryScroll',function()s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end),'dark')}
 local secondary={};local confirming=false;local banked=e.Location=='Stored'or e.Location=='Exhibited'
 local ready=banked and ctx.Status~='ReadOnly'and ctx.Status~='Busy'and ctx.Status~='Updating'and ctx.Status~='Unavailable'
 if ready and ctx.ExhibitHereTankId then
  local on,fn=action(s,e,'Exhibit',{TankId=ctx.ExhibitHereTankId})
  table.insert(primary,act('ExhibitHere',if e.Location=='Exhibited'then 'MOVE HERE'else 'EXHIBIT HERE',on,fn,'gold'))
 elseif ready and ctx.ManageHere then
  local on,fn=action(s,e,'Store');table.insert(primary,act('StoreSpecimen','STORE',on,fn))
  local feature,featureFn=action(s,e,'Feature');local featured=a.FeaturedSpecimenId==e.Id
  table.insert(primary,act('FeatureSpecimen',if featured then 'FEATURED'else 'FEATURE',feature and not featured,featureFn,'gold'))
 elseif ready and ctx.GuideTankId and type(s.guideCollectionTank)=='function'then
  table.insert(primary,act('GuideCompatibleTank',if ctx.Status=='ApproachExhibit'then 'FIND MY TANK'else 'FIND TANK',true,guideTank(s,e,ctx.GuideTankId),'primary'))
 end
 if banked then
  local canFav,favFn=action(s,e,'FavouriteSpecimen',{Favourite=not e.Favourite})
  local canSell,sellFn=action(s,e,'Sell',{Confirm=true})
  local hasSale=e.Sellable and e.SaleCoins~=nil
  table.insert(secondary,act('FavouriteSpecimen',if e.Favourite then '★ FAVOURITE'else '☆ FAVOURITE',ready and canFav,favFn))
  if hasSale then table.insert(secondary,act('SellSpecimen','SELL…',ready and canSell,redraw(s,function()s.SaleConfirm=e.Id end,true),'danger'))end
  -- Destructive confirmation is explicit, current-price and first in the
  -- scroll. Never conceal it under metadata or accidentally sell on a tile.
  if s.SaleConfirm==e.Id and ready and hasSale then
   confirming=true
   local confirmItems={act('CancelSale','KEEP',true,redraw(s,function()s.SaleConfirm=nil end,true)),act('ConfirmPermanentSale','CONFIRM SELL',canSell,sellFn,'danger')}
   local titleHeight=if width<520 then 48+extra else 27+extra;local bodyHeight=if width<520 then 39+extra else 25+extra
   local confirmTop=7+titleHeight+bodyHeight+3
   local confirm=card(body,'ConfirmSale',confirmTop+rowHeight(confirmItems,width,extra)+7,true,rgb(255,100,111))
   simple(confirm,'Title','Permanently sell? '..priceText(e),17,5,titleHeight,true,P.White,true)
   simple(confirm,'ConfirmValue','Fish leaves your collection. Discovery stays.',13,6+titleHeight,bodyHeight,false,P.HudMuted,true)
   actionsRow(confirm,confirmItems,width,confirmTop,extra)
  end
 end
 -- Keep ordinary quick actions in the first row when no physical tank
 -- action exists, or when the real landscape has space without tiny text.
 -- Any overflow remains immediately after the hero, before record metadata.
 if confirming then primary={};secondary={}
 elseif #primary==1 or #primary+#secondary<=columns(width)then
  for _,x in ipairs(secondary)do table.insert(primary,x)end;secondary={}
 end
 local narrow=width<520
 local fields={
  fact('Name',titleName(e),22,if narrow then 46 else 29,true,P.HudText),
  fact('Quality',e.Rarity..' · '..e.Quality..' · '..e.WaterType,14,if narrow then 43 else 27,true,hue(e.Rarity)),
  fact('Mass',V.formatKg(e.MassKg)..' · '..exact(e.Count)..' fish · '..locName(e),16,26,true,P.HudText),
  fact('Value',priceText(e),15,25,true,P.Gold),
  fact('IncomeStatus',preview or V.incomeShareText(income,e),14,if preview and width<520 then 58 else 38,true,if income.Displayed then P.Mint else P.HudMuted),
 }
 local top=8+rowHeight(primary,width,extra)+3
 local panel=card(body,'SpecimenDetail_'..e.Id,top+factsHeight(body,extra,fields)+12,true,hue(e.Rarity))
 actionsRow(panel,primary,width,8,extra);heroFacts(panel,{View=s,Fish=e},body,top,extra,fields)
 if #secondary>0 then
  local f=card(body,'CollectionActions',rowHeight(secondary,width,extra)+12)
  actionsRow(f,secondary,width,7,extra)
 end
 if e.Location=='Stored' and s.Model:mode()=='Aquarium' then
  local profile=s.Model.Private
  local id=s.Model.Context.NearTankId or ctx.GuideTankId
  local tank=id and a.Tanks[id]
  if tank then
   local plan=s.Catalog.Occupancy.Plan(id,tank,profile.Specimens,s.Catalog)
   local ok,why=s.Catalog.Occupancy.CanAccept(id,tank,profile.Specimens,profile.Specimens[e.Id],s.Catalog)
   if plan then
    local info=tostring(tank.WaterType)..' · '..plan.FreeUnits..' free · '..e.BestSize
    note(body,'WhyTank','Why this tank?',info..' · '..(if ok then 'Fits' else tankReason[why] or pretty(why)))
   end
  end
 end
 if e.Location=='Pod'then note(body,'PodReadOnly','In a sealed pod','Return and unload at your dock before managing this specimen.')
 elseif e.Location=='CrashEscrow'then note(body,'EscrowReadOnly','Awaiting recovery','Resolve the actual crash recovery offer first.')
 elseif ctx.Status=='Updating'then note(body,'TankUpdating','Tank status updating','Wait for the confirmed exhibit assignment.')
 elseif ctx.Status=='Busy'then note(body,'TankBusy','Saving collection','Wait for the current owner action.')
 elseif ctx.Status=='ReadOnly'then note(body,'CollectionReadOnly','Read only','Visit your own aquarium to manage this specimen.')
 elseif ctx.Status=='NoCompatibleTank'then
  local anyFit=ctx.CompatibleTankCount>0
  note(body,'NoCompatibleTank',if anyFit then 'Compatible tanks full'else 'No compatible tank',if anyFit then 'Store a displayed fish or expand your aquarium.'else 'Expand your aquarium for this fish’s water and largest size.')
 elseif ctx.GuideTankId then note(body,'ApproachTank',if ctx.Status=='ApproachExhibit'then 'Manage current exhibit'else 'Compatible tank available',pretty(ctx.GuideTankId)..(if ctx.NearReason and tankReason[ctx.NearReason]then ' · '..tankReason[ctx.NearReason]else ' · Approach this tank.'))
 elseif ctx.ManageHere then note(body,'CurrentExhibit','On display',pretty(ctx.CurrentTankId))
 elseif ctx.ExhibitHereTankId then note(body,'ExhibitOptions','Compatible tank nearby',pretty(ctx.ExhibitHereTankId))end
 local f=card(body,'SpecimenRecord',94+extra*3,false,hue(e.Rarity))
 simple(f,'Size',sizeBreakdown(e),15,5,27+extra,true,P.HudText,true)
 simple(f,'Appeal',if e.AttractionPoints~=nil then 'Base appeal: '..exact(e.AttractionPoints)else 'Base appeal unavailable',14,33+extra,24+extra,false,P.Gold,true)
 simple(f,'Date','Captured: '..V.date(e.CapturedAt),13,58+extra*2,26+extra,false,P.HudMuted,true)
end
function V.animals(s,body)
 ensureScope(s)
 local p=s.Model.Private;local a=p and p.Aquarium;local extra=T.textExtra()
 if not a then note(body,'CollectionLoading','Collection loading','Wait for your private owner profile.');return end
 local allRows=V.specimenRows(p,s.Catalog)
 local tutorial=s.Model:tutorial();local near=s.Model.Context.NearTankId
 if tutorial and (tutorial.Id=='Choose'or (tutorial.Id=='Income'and tutorial.Target=='OwnAquarium'))and near and not s.ShowFullAnimals then
  local tank=dict(a.Tanks)[near];local selected=nil
  if tank then for _,e in ipairs(allRows)do if e.Location=='Stored' and tankContext(s,e).ExhibitHereTankId==near then selected=e;break end end end
  if selected then
   local f=card(body,'TutorialSpecimen',154+extra*2,true);heroArt(s,f,selected,12,12,68,68)
   label(f,'Title','Exhibit your '..selected.Name,19,0,6,1,42+extra,{Bold=true,Color=P.HudText,Offset=91,Width=-103,Wrap=true})
   label(f,'Detail',selected.SizeClass..' · '..V.formatKg(selected.MassKg),14,0,47+extra,1,35+extra,{Color=P.HudMuted,Offset=91,Width=-103,Wrap=true})
   local on,fn=action(s,selected,'Exhibit',{TankId=near});button(f,'TutorialExhibit','EXHIBIT FISH',on,fn,'gold',nil,97+extra*2,nil,46)
   local b=card(body,'FullCollection',62);button(b,'AllFish','VIEW COLLECTION',true,redraw(s,function()s.ShowFullAnimals=true end,true),'dark',nil,8,nil,44);return
  end
 end
 local nearTank=near and dict(a.Tanks)[near]
 local plan=nearTank and s.Model.Context.OwnPlot==true and s.Model:mode()=='Aquarium'and s.Catalog.Occupancy.Plan(near,nearTank,p.Specimens,s.Catalog)
 if s.AnimalAcceptTank and s.AnimalAcceptTank~=near then s.AnimalAcceptTank=nil end
 if s.AnimalTankFilter and (not a.Tanks[s.AnimalTankFilter]or s.AnimalTankFilter~=near)then s.AnimalTankFilter=nil end
 local contextual=plan and (s.AnimalTankFilter==near or s.AnimalAcceptTank==near)
 if plan then
  local wide=body.Size.X.Offset>=520
  local height=if wide then 82+extra*2 else 110+extra*3
  local compact=card(body,'ActualTankOccupancy',height)
  local space=exact(plan.FishCount)..' fish · '..exact(plan.UsedUnits)..' / '..exact(plan.Capacity)..' space'..(if plan.FreeUnits==0 then ' · FULL'else '')
  if wide then
   label(compact,'TankTitle',pretty(near),17,0,3,.46,27+extra,{Bold=true,Color=P.HudText,Wrap=true})
   label(compact,'TankSpace',space,14,.46,3,.54,27+extra,{Bold=true,Color=if plan.FreeUnits==0 then P.Gold else P.Mint,X=Enum.TextXAlignment.Right,Offset=2,Width=-12,Wrap=true})
  else
   simple(compact,'TankTitle',pretty(near),17,3,23+extra,true,P.HudText)
   simple(compact,'TankSpace',space,14,27+extra,25+extra,true,if plan.FreeUnits==0 then P.Gold else P.Mint)
  end
  local canAdd=false
  if plan.FreeUnits>0 then
   for _,entry in ipairs(allRows)do if entry.Location=='Stored'and p.Specimens[entry.Id] and s.Catalog.Occupancy.CanAccept(near,nearTank,p.Specimens,p.Specimens[entry.Id],s.Catalog)then canAdd=true;break end end
  end
  local y=if wide then 32+extra else 55+extra*2
  button(compact,'TankAddFish',if plan.FreeUnits==0 then 'TANK FULL'else 'ADD FISH',canAdd,redraw(s,function()s.AnimalFilter='Stored';s.AnimalSpecies='All';s.AnimalWater='All';s.AnimalRarity='All';s.AnimalTankFilter=nil;s.AnimalAcceptTank=near;s.AnimalPage=1;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end,true),'gold',0,y,1/3,44+extra,9,-13)
  button(compact,'TankViewFish','TANK FISH',plan.EntryCount>0,redraw(s,function()s.AnimalFilter='Exhibited';s.AnimalSpecies='All';s.AnimalWater='All';s.AnimalRarity='All';s.AnimalTankFilter=near;s.AnimalAcceptTank=nil;s.AnimalPage=1;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end,true),'dark',1/3,y,1/3,44+extra,4,-8)
  button(compact,'TankAllFish','ALL FISH',true,redraw(s,function()s.ShowFullAnimals=true;s.AnimalFilter='All';s.AnimalSpecies='All';s.AnimalWater='All';s.AnimalRarity='All';s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil;s.AnimalPage=1;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end,true),'dark',2/3,y,1/3,44+extra,4,-13)
 end
 resetIfStale(s,allRows)
 local filters=filterModel(s)
 if not contextual then filters.Search=s.AnimalSearch end
 local rows=V.filtered(allRows,p,s.Catalog,filters)
 if s.RestoreFish and not s.Model.SelectedSpecimen then
  s.AnimalPage=V.page(rows,s.AnimalPage,s.RestoreFish).Page
 end
 local result=V.page(rows,s.AnimalPage,s.Model.SelectedSpecimen)
 s.AnimalPage=result.Page;s.Model.SelectedSpecimen=result.Selected
 if not result.Selected then s.SaleConfirm=nil end
 if result.Hero then inspect(s,body,result.Hero);return end
 -- A chosen tank already filters the list by real compatible/current
 -- occupancy. Keep generic collection summary/filters in ALL FISH, not
 -- above the actual fish pictures in a short landscape tank panel.
 if not contextual then
  local wide=body.Size.X.Offset>=520;local top=card(body,'CollectionSummary',if wide then 37+extra else 72+extra*2)
  local fish=0;for _,entry in ipairs(allRows)do fish+=entry.Count end
  label(top,'CollectionCount',exact(#allRows)..' entries · '..exact(fish)..' fish',19,0,4,if wide then .48 else 1,31+extra,{Bold=true,Color=P.HudText,Wrap=true})
  label(top,'AquariumIncome',V.poolRateText(V.income(p,nil,s.Catalog).PoolCoinsPerMin),13,if wide then .48 else 0,if wide then 4 else 34+extra,if wide then .52 else 1,31+extra,{Bold=true,Color=P.Mint,Offset=if wide then 2 else 12,Width=if wide then -10 else -24,Wrap=true})
  renderFilters(s,body,allRows)
  if #allRows>V.PageSize or s.AnimalSearch then
   local bar=card(body,'FishSearch',56+extra)
   local input=T.make('TextBox',bar,{Name='SpeciesQuery',PlaceholderText='Fish name',Text=s.AnimalSearch or '',ClearTextOnFocus=false,
    TextSize=16+extra,Font=Enum.Font.GothamBold,TextColor3=P.HudText,PlaceholderColor3=P.HudMuted,BackgroundColor3=P.Deep,
    Size=UDim2.new(1,if s.AnimalSearch then -151 else -101,0,44+extra),Position=UDim2.fromOffset(7,6),Selectable=true,ZIndex=6})
   local function submit()
    if s.Body~=body or s.Model.Private~=p or s.Model.Panel~='Animals' then return end
    local q=input.Text:match('^%s*(.-)%s*$')
    if q=='' then q=nil end
    if q==s.AnimalSearch then return end
    s.AnimalSearch=q;resetPage(s);s:uiCue('UI.Select');s:refreshModal()
   end
   button(bar,'FindFish','FIND',true,submit,'primary',1,6,0,44+extra,if s.AnimalSearch then -73 else -88,if s.AnimalSearch then 66 else 80)
   if s.AnimalSearch then
    button(bar,'ClearFishSearch','CLEAR',true,function()
     if s.Body~=body or s.Model.Panel~='Animals' then return end
     s.AnimalSearch=nil;resetPage(s);s:uiCue('UI.Select');s:refreshModal()
    end,'dark',1,6,0,44+extra,-142,64)
   end
   if input.FocusLost then input.FocusLost:Connect(function(enter)if enter then submit()end end) end
  end
 end
 galleryRows(body,result.Items,'SpecimenGallery',function(row,e,layout,col)
  galleryTile(s,row,e.Id,e,layout,col,'Details',openGallery(s,'AnimalGalleryScroll',function()s.Model.SelectedSpecimen=e.Id;s.SaleConfirm=nil end),false)
 end)
 if result.Pages>1 then
  local f=card(body,'CollectionPagination',57+extra);button(f,'PreviousPage','‹ PREV',result.Page>1,redraw(s,function()s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil;s.AnimalPage=result.Page-1 end,true),'dark',0,6,.28,44+extra,9,-12)
  label(f,'PageLabel',result.Page..' / '..result.Pages..' · '..result.Total,13,.28,5,.44,46+extra,{Bold=true,Color=P.HudText,X=Enum.TextXAlignment.Center,Offset=2,Width=-4,Wrap=true})
  button(f,'NextPage','NEXT ›',result.Page<result.Pages,redraw(s,function()s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil;s.AnimalPage=result.Page+1 end,true),'dark',.72,6,.28,44+extra,3,-12)
 end
 if result.Total==0 then note(body,'EmptyCollection','No matching specimens','Try another filter, or secure fish and return to your dock.')end
end
function V.visit(s,body)
 local p=s.Model.ViewedPlot;local data=ViewRules.PublicExhibits(p,s.Catalog);local extra=T.textExtra()
 if s.Model.Private and p and p.OwnerUserId~=s.Model.Private.OwnerUserId then
  local hunt,item=ViewRules.hunt(p,data.Rows,s.Hunt,false)
  s.Hunt=hunt
  local function current()return s.Model.Panel=='Visit' and s.Model.ViewedPlot==p and s.Hunt==hunt end
  if item then
   local won=hunt.Answer==item.SpeciesId
   note(body,'SpotSpecies',if won then item.Name else 'Spot the species',
    if won then item.WaterType..' · '..item.Rarity..' · '..item.Count..' on display here'
    else (if hunt.Answer then 'Try again · ' else '')..pretty(item.TankId)..' · fish '..item.DisplayIndex..' · '..item.SizeClass)
   local function choice(id,title,fn)
    local f=card(body,'HuntRow_'..id,52)
    button(f,'Hunt_'..id,title,true,function()if current()then fn();s:refreshModal()end end,'primary',0,4,1,44)
   end
   if won then
    if #data.Rows>1 then choice('Next','FIND ANOTHER',function()s.Hunt=ViewRules.hunt(p,data.Rows,hunt,true)end) end
   else
    local choices={[item.SpeciesId]=item.Name};local n=1
    for _,other in ipairs(data.Rows)do
     if not choices[other.SpeciesId] then choices[other.SpeciesId]=other.Name;n+=1 end
     if n==3 then break end
    end
    local keys={};for id in pairs(choices)do table.insert(keys,id)end;table.sort(keys)
    for _,id in ipairs(keys)do choice(id,choices[id],function()hunt.Answer=id end) end
   end
  end
  local home=card(body,'HuntExit',52)
  button(home,'VisitHome','BACK HOME',true,function()if current() then s:visit(s.Model.Private.PlotId) end end,'dark',0,4,1,44)
 end
 if not data.Ready then note(body,'VisitLoading','Aquarium unavailable','Wait for the confirmed public exhibit list.');return end
 local info=card(body,'PublicExhibitSummary',86+extra*2)
 label(info,'PublicAquariumName',p.Name or 'Aquarium',21,0,4,1,29+extra,{Bold=true,Color=P.HudText,Wrap=true})
 simple(info,'PublicExhibitCount',exact(#data.Rows)..' exhibits · '..exact(data.EmptyTanks)..' empty tanks · READ ONLY',14,34+extra,25+extra,true,P.Mint,true)
 local visitor=if int(p.VisitorsPerMin,0,1e12)then exact(p.VisitorsPerMin)..' visitors/min'else nil
 local facts=if type(p.AccreditationName)=='string'and p.AccreditationName~=''then p.AccreditationName else nil
 simple(info,'PublicStats',(visitor or 'Public exhibits')..(if facts then ' · '..facts else ''),13,60+2*extra,20,false,P.HudMuted,true)
 if type(p.TrophyTitle)=='string'and p.TrophyTitle~=''then note(body,'PublicTrophy',p.TrophyTitle,'Owner trophy')end
 galleryRows(body,data.Rows,'VisitGallery',function(row,item,layout,col)
  galleryTile(s,row,'PublicTank_'..item.TankId..(if item.DisplayIndex>1 then '_'..item.DisplayIndex else ''),item,layout,col,'PublicExhibit',nil,false,true)
 end)
 if #data.Rows==0 then note(body,'NoPublicExhibits','No fish on display yet','Browse again after the owner exhibits their collection.')end
end
local function ratio(a,b)return if finite(a)and finite(b)and b>0 then math.clamp(a/b,0,1) else 0 end
local function pair(a,b,unit)return if finite(a)and finite(b)then (if unit=='kg' then V.formatKg(a):gsub(' kg$','')..' / '..V.formatKg(b)else exact(a)..' / '..exact(b)..' '..unit)else 'Awaiting manifest' end
local function meter(parent,name,value,limit,text,y,extra,color)
 pictogram(parent,if name=='PodCount'then 'Cargo'else 'Mass',12,y,23,23,color);label(parent,name..'Value',text,17,0,y,1,24+extra,{Bold=true,Color=P.White,Offset=40,Width=-52,Wrap=true});local b=T.bar(parent,name,color,8);b.Object.Position=UDim2.fromOffset(12,y+27+extra);b.Object.Size=UDim2.new(1,-24,0,8);b:set(ratio(value,limit));T.edge(b.Object,rgb(2,9,22),2,0);return b
end
-- Expedition cargo is a small read-only manifest, distinct from the
-- owner's permanent gallery. Keep actual count and mass separate, use
-- approved picture art (or its honest symbolic fallback), no sales,
-- income, gear, or hidden action on any cargo card.
local function cargoGrid(s,body,rows)
 local extra=T.textExtra();local usable=math.max(104,body.Size.X.Offset-16);local gap=8
 local cols=if usable>=620 then 4 elseif usable>=400 then 3 elseif usable>=236 then 2 else 1
 local width=math.floor((usable-(cols-1)*gap)/cols);local artH=math.clamp(math.floor(width*.55),62,100)
 local nameH=if width<126 then 20+extra else 22+extra;local metaH=18+extra;local factsH=22+extra
 local cellH=artH+5+nameH+metaH+factsH+7;local row=nil
 for i,item in ipairs(rows)do
  local col=(i-1)%cols
  if col==0 then row=T.make('Frame',body,{Name='CargoGalleryRow_'..i,Size=UDim2.new(1,-2,0,cellH),BackgroundTransparency=1,BorderSizePixel=0,LayoutOrder=#body:GetChildren(),ZIndex=2})end
  local tone=hue(item.Rarity)
  local tile=T.panel(row,'CargoSpecimen_'..item.Id,'dark');tile.Position=UDim2.fromOffset(col*(width+gap),0);tile.Size=UDim2.fromOffset(width,cellH);tile.ZIndex=3;tile.BackgroundTransparency=0;tile:SetAttribute('HUDTransparency',0)
  tile.Active=false;tile.Selectable=false;tile.Interactable=false
  local g=tile:FindFirstChildOfClass('UIGradient');if g then g.Color=ColorSequence.new(tone:Lerp(rgb(15,43,74),.70),rgb(9,24,43))end
  trim(tile,tone,11,false)
  local f=shell(tile,'CargoArtwork_'..item.SpeciesId,5,5,width-10,artH,item.Quality,false,item.Rarity)
  if not imageArt(s,f,item)then glyph(f,false,item.Rarity,item.Quality,item.SpeciesId);pendingArt(f)end
  local y=artH+5
  label(tile,'CargoName',item.Name,if width<126 then 13 else 16,0,y,1,nameH,{Bold=true,Color=P.HudText,Offset=4,Width=-8,X=Enum.TextXAlignment.Center});y+=nameH
  label(tile,'CargoRaritySize',tostring(item.Rarity)..' · '..tostring(item.SizeClass),if width<126 then 10 else 12,0,y,1,metaH,{Bold=true,Color=tone,Offset=3,Width=-6,X=Enum.TextXAlignment.Center});y+=metaH
  label(tile,'CargoCountMass',exact(item.Count)..' fish · '..V.formatKg(item.MassKg),if width<126 then 11 else 13,0,y,1,factsH,{Bold=true,Color=P.White,Offset=3,Width=-6,X=Enum.TextXAlignment.Center})
 end
end
function V.tripRows(p,cat,ids)
 if type(ids)~='table'then return {}end
 return candidateRows(p,cat,nil,ids,nil,{Stored=true,Exhibited=true})
end
function V.inventory(s,body)
 ensureScope(s)
 if s.TripFilter then
  local p=s.Model.Private
  local entries=V.tripRows(p,s.Catalog,s.TripFilter)
  if #entries==0 then note(body,'TripEmpty','This trip','No fish from this delivery remain in your collection.');return end
  local count=0
  for _,item in ipairs(entries)do count+=item.Count end
  note(body,'TripSummary','This trip · '..count..' fish',#entries..' collection entries')
  for _,item in ipairs(entries)do
   local destination=item.TankId and pretty(item.TankId)
   if not destination then
    local tanks=dict(p.Aquarium).Tanks
    if type(tanks)~='table' then destination='Stored · tank information unavailable'
    else
     local options={}
     for id,tank in pairs(tanks)do
      if s.Catalog.Occupancy.CanAccept(id,tank,p.Specimens,p.Specimens[item.Id],s.Catalog)then table.insert(options,id)end
     end
     table.sort(options)
     destination=if options[1] then 'Fits '..pretty(options[1]) else 'Stored · no matching space'
    end
   end
   note(body,'Trip_'..item.Id,item.Name..' × '..item.Count,item.BestSize..' · '..destination)
  end
  local f=card(body,'TripAction',52)
  button(f,'TripHome','MY AQUARIUM',true,function()
   if s.Model.Private==p then
    if s.Model:mode()=='Aquarium' then s:open('Animals',true) else s:visit(p.PlotId) end
   end
  end,'primary',0,4,1,44)
  return
 end
 local c=V.cargo(s.Model.Private,s.Model.Vehicle,s.Model.Capture,s.Catalog);local extra=T.textExtra()
 if not c.Active then note(body,'NoActiveCargo','No active expedition','Board your submarine to view its sealed cargo.');return end
 if not c.Ready then note(body,'CargoLoading','Cargo loading','Waiting for your current expedition manifest.');return end
 local wide=body.Size.X.Offset>=360
 local f=card(body,'CargoCounters',if wide then 94+extra*2 else 140+extra*3)
 label(f,'Kicker','READ ONLY',13,0,3,if wide then .36 else 1,23+extra,{Bold=true,Color=P.White,Wrap=true})
 local countText=if finite(c.FishCount)then exact(c.FishCount)..' fish in ordinary pods'else 'Fish count awaiting manifest'
 local y=if wide then 27+extra else 25+extra
 if wide then
  label(f,'FishCount',countText,13,.36,3,.64,23+extra,{Bold=true,Color=P.HudMuted,X=Enum.TextXAlignment.Right,Offset=0,Width=-12})
  for i,row in ipairs({{'PodCount',c.PodCount,c.PodCapacity,pair(c.PodCount,c.PodCapacity,'pods'),P.Cyan},{'Mass',c.MassKg,c.CapacityKg,pair(c.MassKg,c.CapacityKg,'kg'),if c.OverLimit then P.Coral else P.Mint}})do
   local lane=T.make('Frame',f,{Name=row[1]..'Lane',Position=UDim2.new((i-1)*.5,0,0,y),Size=UDim2.new(.5,0,0,56+extra),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=f.ZIndex+1})
   meter(lane,row[1],row[2],row[3],row[4],0,extra,row[5])
  end
 else
  meter(f,'PodCount',c.PodCount,c.PodCapacity,pair(c.PodCount,c.PodCapacity,'pods'),y,extra,P.Cyan)
  meter(f,'Mass',c.MassKg,c.CapacityKg,pair(c.MassKg,c.CapacityKg,'kg'),y+43+extra,extra,if c.OverLimit then P.Coral else P.Mint)
  simple(f,'FishCount',countText,13,113+extra*3,23,true,P.HudMuted,true)
 end
 if finite(c.LargeCapacity)and c.LargeCapacity>0 then
  local b=card(body,'GiantCapsule',if wide then 78+extra else 107+extra*2)
  if wide then
   label(b,'Title','GIANT CAPSULE',13,0,4,.5,20+extra,{Bold=true,Color=P.Gold})
   label(b,'GiantCount',pair(c.LargeCount,c.LargeCapacity,'capsules'),15,0,27+extra,.5,24+extra,{Bold=true,Color=P.White})
   local lane=T.make('Frame',b,{Name='GiantMassLane',Position=UDim2.new(.5,0,0,17),Size=UDim2.new(.5,0,0,52+extra),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=b.ZIndex+1})
   meter(lane,'GiantMass',c.LargeMassKg,c.LargeCapacityKg,pair(c.LargeMassKg,c.LargeCapacityKg,'kg'),0,extra,P.Gold)
  else
   simple(b,'Title','GIANT CAPSULE',14,3,23+extra,true,P.Gold)
   meter(b,'GiantMass',c.LargeMassKg,c.LargeCapacityKg,pair(c.LargeMassKg,c.LargeCapacityKg,'kg'),28+extra,extra,P.Gold)
   simple(b,'GiantCount',pair(c.LargeCount,c.LargeCapacity,'capsules'),14,71+extra*2,29,true,P.HudText,true)
  end
 end
 if c.OverLimit then note(body,'CargoLimit','Cargo at capacity','Return to your dock before securing more specimens.')end
 if c.Syncing then note(body,'SyncingCargo','Updating manifest','Confirmed totals and specimen records are synchronising.')end
 cargoGrid(s,body,c.Rows)
 if #c.Rows==0 and not c.Syncing then note(body,'EmptyCargo','No sealed fish yet','Secure a fish to fill your capture pods.')end
 local footer=card(body,'ReturnCargo',38+extra)
 simple(footer,'ReturnHint','Return to your dock to unload.',14,3,32+extra,true,P.HudText,true)
end
return V
