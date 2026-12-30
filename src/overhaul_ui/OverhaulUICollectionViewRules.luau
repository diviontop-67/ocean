--!nonstrict
-- Read-only projections for the selected fish detail. Use the current accepted
-- private profile, not the gallery row captured by a previous button callback.
-- A presentation hint is never owner-action authority; the actual controller
-- must still authorize and revalidate the normal server action on activation.
local UI=if script and script.Parent then require(script.Parent.OverhaulUIModel) else require('./OverhaulUIModel')
local R={}
local MAX=1e12
local function integer(n,min,max)
 return type(n)=='number'and n==n and n>=min and n<=max and n%1==0
end
local function id(v)return type(v)=='string'and #v>0 and #v<=128 end
local function dict(v)return if type(v)=='table'then v else {} end
local function numberText(n)
 -- Format known bounded integers without scientific notation, including
 -- large real profiles. The rate below uses exact integer arithmetic.
 local s=string.format('%.0f',n)
 local reversed=s:reverse():gsub('(%d%d%d)','%1,'):reverse()
 return (reversed:gsub('^,',''))
end
function R.Rate(perMinute)
 if not integer(perMinute,0,MAX)then return nil end
 -- Per-minute is the actual canonical allocated integer. The per-second
 -- decimal is its rounded display conversion, not a second earning system.
 -- Units are explicit even for a zero estimate.
 local coins=perMinute*UI.CoinScale
 local scaled=math.floor(coins/60)*100+math.floor(((coins%60)*100+30)/60)
 local whole=math.floor(scaled/100);local remainder=scaled%100
 local decimals=if remainder==0 then ''elseif remainder%10==0 then '.'..tostring(remainder/10)else string.format('.%02d',remainder)
 local approximate=coins%3~=0
 local seconds=(if approximate then '~'else '')..numberText(whole)..decimals
 return {PerMinute=perMinute,PerSecond=perMinute/60,Approximate=approximate,
  SecondsLabel=seconds..' Coins/s',MinuteLabel=numberText(coins)..'/min',ShortLabel=seconds..'/s',
  Text=seconds..' Coins/s ('..numberText(coins)..'/min)'}
end
local locations={Stored=true,Exhibited=true,Pod=true,CrashEscrow=true}
local function specimen(profile,specimenId,catalog)
 if not id(specimenId)or type(profile)~='table'or type(catalog)~='table'
  or type(catalog.SchoolBestSize)~='function'or type(catalog.Compatible)~='function'then return nil end
 local a=dict(profile.Aquarium);local s=dict(profile.Specimens)[specimenId]
 if type(s)~='table'or s.Id~=specimenId or not locations[s.Location]or not id(s.SpeciesId)then return nil end
 local d=dict(catalog.Species)[s.SpeciesId]
 if type(d)~='table'or not integer(s.Count,1,7)or d.Apex==true and s.Count~=1 then return nil end
 local best=catalog.SchoolBestSize(s.SizeClass,s.Count,s.SchoolSizes)
 if not best then return nil end
 return s,a,best
end
local function ownedTank(a,catalog,tankId)
 if not id(tankId)then return nil end
 local t=dict(a.Tanks)[tankId];local d=dict(catalog.Tanks)[tankId]
 if type(t)~='table'or type(d)~='table'or not id(d.RoomId)or (a.Construction==nil and dict(a.Rooms)[d.RoomId]~=true)
  or t.RoomId~=d.RoomId or t.SizeClass~=d.SizeClass then return nil end
 local validWater=if d.SelectableWater==true then t.WaterType=='Freshwater'or t.WaterType=='Saltwater'else t.WaterType==d.WaterType
 if not validWater or not catalog.Occupancy.ReadIds(t)then return nil end
 return t
end
local function exactAssignment(s,a,catalog,best)
 -- Full catalogue scan is bounded by the nine authored tank slots, not
 -- collection size. Contradictory/partially replicated assignment data
 -- does not become a fake zero income, exhibit destination or CTA.
 local count=0;local assigned=nil
 for tankId in pairs(dict(catalog.Tanks))do
  local raw=dict(a.Tanks)[tankId]
  if type(raw)=='table'and catalog.Occupancy.Contains(raw,s.Id)then count+=1;assigned=tankId end
 end
 if s.Location~='Exhibited'then return count==0 and s.TankId==nil,nil end
 if count~=1 or assigned~=s.TankId then return false,nil end
 local t=ownedTank(a,catalog,assigned)
 if not t or not catalog.Compatible(s.SpeciesId,best,assigned,t.WaterType)then return false,nil end
 return true,assigned
end
function R.Income(profile,specimenId,catalog)
 local s,a,best=specimen(profile,specimenId,catalog)
 if not s then return {Status='Unavailable',Text='Income unavailable'}end
 local coherent,tankId=exactAssignment(s,a,catalog,best)
 local school=s.Count>1
 local pool=if integer(a.CoinsPerMin,0,MAX)then a.CoinsPerMin else nil
 if not coherent then return {Status='Updating',Location=s.Location,School=school,Text='Display status updating'}end
 if s.Location~='Exhibited'then return {Status='NotDisplayed',Location=s.Location,Displayed=false,School=school,PoolCoinsPerMin=pool,
  PerMinute=0,PerSecond=0,Approximate=false,Text='Income: 0 Coins/s'..(if school then ' · school total'else ''),CompactText='0 Coins/s'}end
 local common={Status='Displayed',Location=s.Location,Displayed=true,School=school,TankId=tankId,PoolCoinsPerMin=pool}
 local rate=if pool and integer(s.EstimatedCoinsPerMin,0,pool)then R.Rate(s.EstimatedCoinsPerMin)else nil
 if not rate then
  common.Status='EstimateUpdating';common.Text='Est. base income updating';common.CompactText='Income updating';return common
 end
 -- This is the existing server-allocated *base* forecast of this exhibit
 -- (whole school entry), not the sale price, promised payout or pass bonus.
 common.PerMinute=rate.PerMinute;common.PerSecond=rate.PerSecond;common.Approximate=rate.Approximate
 common.Estimated=true;common.Text='Est. base income: '..rate.Text..(if school then ' · school total'else '')
 common.CompactText='Est. base '..rate.SecondsLabel..(if school then ' · school total'else '')
 common.Badge='Est. '..rate.ShortLabel
 return common
end
-- ctx is the live TankContext result, already filtered for capacity, fit and ownership.
function R.DisplayPreview(profile,specimenId,ctx,catalog)
 local tankId=ctx.ExhibitHereTankId or ctx.GuideTankId
 local s,a=specimen(profile,specimenId,catalog)
 if not s or s.Location~='Stored' or not ownedTank(a,catalog,tankId) then return nil end
 if a.Construction and not dict(a.Construction.PublicTanks)[tankId] then return 'Private tank · open to visitors to earn' end
 if not integer(a.AttractionPoints,0,MAX) or not integer(a.RoomFlowCap,0,MAX)
  or not integer(a.Ticket,1,MAX) or not integer(a.LastIncomeAt,0,MAX)
  or type(a.Decorations)~='table' or type(a.TreatUntil)~='table' then return nil end
 local visitors=catalog.VisitorRate(a.AttractionPoints,a.RoomFlowCap)
 if visitors*a.Ticket~=a.CoinsPerMin then return nil end
 if visitors==a.RoomFlowCap then return 'Visitor limit reached · +0 Coins/s' end
 local points=a.AttractionPoints+catalog.ExhibitAppeal(a,tankId,s,a.LastIncomeAt)
 local rate=R.Rate((catalog.VisitorRate(points,a.RoomFlowCap)-visitors)*a.Ticket)
 if rate then return 'Display · est. aquarium gain +'..rate.SecondsLabel..' (base)' end
 return nil
end
local function validScope(profile,scope)
 return type(scope)=='table'and scope.Mode=='Aquarium'and scope.OwnPlot==true
  and integer(profile.OwnerUserId,1,MAX)and integer(profile.Generation,1,MAX)and id(profile.PlotId)
  and scope.OwnerUserId==profile.OwnerUserId and scope.Generation==profile.Generation and scope.PlotId==profile.PlotId
end
function R.TankContext(profile,specimenId,scope,catalog)
 local s,a,best=specimen(profile,specimenId,catalog)
 local out={Status='Unavailable',AvailableTankIds={},CompatibleTankCount=0,ManageHere=false}
 if not s then return out end
 out.Location=s.Location;out.BestSize=best;out.SpecimenId=specimenId
 local coherent,current=exactAssignment(s,a,catalog,best)
 if not coherent then out.Status='Updating';return out end
 out.CurrentTankId=current
 if s.Location=='Pod'or s.Location=='CrashEscrow'then out.Status='ReadOnly';out.Reason=if s.Location=='Pod'then 'UnloadFirst'else 'CrashRecoveryRequired';return out end
 -- Every candidate is a real currently owned tank in an unlocked room.
 -- The caller supplies the accepted local plot/generation/mode and live
 -- NearTankId, never the selection's old captured "near" value.
 if not validScope(profile,scope)then out.Status='ReadOnly';out.Reason='OwnerInteractionRequired';return out end
 if scope.Busy==true then out.Status='Busy';out.Reason='ProfileBusy';return out end
 local near=scope.NearTankId
 for tankId in pairs(dict(catalog.Tanks))do
  local t=ownedTank(a,catalog,tankId)
  if not t then continue end
  local fit,why=catalog.Compatible(s.SpeciesId,best,tankId,t.WaterType)
  if fit then out.CompatibleTankCount+=1 end
  local accept,reason=catalog.Occupancy.CanAccept(tankId,t,profile.Specimens,s,catalog)
  if tankId==near then
   out.NearTankId=tankId;out.NearReason=if not fit then why elseif not accept then reason else nil
  end
  if fit and accept and tankId~=current then table.insert(out.AvailableTankIds,tankId)end
 end
 table.sort(out.AvailableTankIds)
 if id(near)and not out.NearTankId then out.NearReason='TankUnavailable'end
 if current and near==current then out.Status='ManageHere';out.ManageHere=true;return out end
 if near and table.find(out.AvailableTankIds,near)then
  out.Status='ExhibitHere';out.ExhibitHereTankId=near;return out
 end
 if current then out.Status='ApproachExhibit';out.GuideTankId=current;return out end
 if #out.AvailableTankIds>0 then
  out.Status='ApproachTank';out.GuideTankId=out.AvailableTankIds[1];return out
 end
 out.Status='NoCompatibleTank'
 return out
end
-- Actual public exhibit DTO only: never accept private specimen IDs,
-- owner economy, hidden discovery records or synthetic capture inventory.
function R.PublicExhibits(plot,catalog)
 local out={Ready=false,Rows={},EmptyTanks=0}
 if type(plot)~='table'or plot.Occupied~=true or plot.Loading==true or not integer(plot.OwnerUserId,1,MAX)
  or not integer(plot.Generation,1,MAX)or not id(plot.PlotId)or type(plot.Tanks)~='table'or type(catalog)~='table'or type(catalog.Compatible)~='function'then return out end
 out.Ready=true
 for tankId,d in pairs(dict(catalog.Tanks))do
  local t=dict(plot.Tanks)[tankId]
  if type(t)~='table'or type(d)~='table'or t.RoomId~=d.RoomId or t.SizeClass~=d.SizeClass or dict(plot.Rooms)[d.RoomId]~=true then continue end
  local water=if d.SelectableWater==true then t.WaterType=='Freshwater'or t.WaterType=='Saltwater'else t.WaterType==d.WaterType
  if not water then continue end
  local entries=if type(t.Specimens)=='table'and t.Specimen==nil then t.Specimens elseif type(t.Specimen)=='table'and t.Specimens==nil then {t.Specimen}else nil
  if t.Specimen==nil and t.Specimens==nil then out.EmptyTanks+=1;continue end
  local plan=entries and catalog.Occupancy.PlanEntries(tankId,t.WaterType,entries,catalog)
  if not plan then continue end
  for index,sp in ipairs(entries)do
   local known=dict(catalog.Species)[sp.SpeciesId]
   table.insert(out.Rows,{TankId=tankId,DisplayIndex=index,SpeciesId=sp.SpeciesId,Name=known.Name,Rarity=known.Rarity,
    WaterType=t.WaterType,SizeClass=sp.SizeClass,Count=sp.Count,
    Quality=if sp.Quality=='Secure'or sp.Quality=='Perfect'then sp.Quality else nil,Featured=sp.Featured==true})
  end
 end
 table.sort(out.Rows,function(a,b)if a.Featured~=b.Featured then return a.Featured end;return if a.TankId==b.TankId then a.DisplayIndex<b.DisplayIndex else a.TankId<b.TankId end)
 return out
end
-- No private identifier or interaction assertion. The quiz is scoped to a public slot.
function R.hunt(plot,rows,prior,nextRound)
 if not plot or not plot.Occupied or plot.Loading or #rows==0 then return nil end
 local h=prior
 if not h or h.Owner~=plot.OwnerUserId or h.Generation~=plot.Generation or h.Plot~=plot.PlotId then
  h={Owner=plot.OwnerUserId,Generation=plot.Generation,Plot=plot.PlotId,Seen={}}
 end
 local available={}
 for _,item in ipairs(rows)do
  local key=item.TankId..'/'..item.DisplayIndex..'/'..item.SpeciesId
  if key==h.Key and not nextRound then return h,item end
  if not h.Seen[key] then table.insert(available,item) end
 end
 if h.Key and not nextRound then return nil end
 if #available==0 then h.Seen={};available=rows end
 local item=available[1]
 h.Key=item.TankId..'/'..item.DisplayIndex..'/'..item.SpeciesId
 h.Seen[h.Key]=true;h.Answer=nil
 return h,item
end
return R
