--!nonstrict
-- Aquarium care presentation only, never encounter/weapon/targeting state.
-- Existing ExhibitTankView exposes Featured/TreatActive, NOT CurrentHealth.
-- Optional future care health read adapter is explicitly disabled by default.
-- No synthetic health, no persistent specimen identity, no client writes.
local R={}
R.SourceOnly=true
R.NativeActivationAllowed=false
local function finite(v)return type(v)=="number" and v==v and v>-math.huge and v<math.huge end
local function int(v)return finite(v) and v>=0 and v<=9007199254740991 and v%1==0 end
local function key(v,max)return type(v)=="string" and #v>0 and #v<=max and string.match(v,"^[%w_:%-%.]+$")~=nil end
function R.scope(v)
 if type(v)~="table"or not key(v.PlotId,64)or not int(v.PlotGeneration)or not int(v.PresentationRevision)or type(v.FloorId)~="string"or not string.match(v.FloorId,"^F0[1-5]$")then return nil end
 return {PlotId=v.PlotId,PlotGeneration=v.PlotGeneration,PresentationRevision=v.PresentationRevision,FloorId=v.FloorId}
end
function R.same(a,b)
 return a~=nil and b~=nil and a.PlotId==b.PlotId and a.PlotGeneration==b.PlotGeneration and a.PresentationRevision==b.PresentationRevision and a.FloorId==b.FloorId
end
local function rowIdentity(row)
 return type(row)=="table"and key(row.VisualKey,96)and key(row.SpeciesId,64)
end
local function status(row)
 if row.Featured==true and row.TreatActive==true then return "Featured • Treat active"end
 if row.Featured==true then return "Featured"end
 if row.TreatActive==true then return "Treat active"end
 return nil
end
-- This future opt-in DTO is not present in current repository. Its producer
-- must be an independently approved authoritative aquarium care projection.
-- Caller supplies it separately, never from the existing roster/capture Guard.
function R.readCareHealth(authority,current,row,enabled)
 if enabled~=true or type(authority)~="table"or authority.Authority~="AquariumCareHealthV1"or not rowIdentity(row)or not R.same(R.scope(authority),current)or authority.VisualKey~=row.VisualKey or authority.SpeciesId~=row.SpeciesId then return nil end
 local c,m=authority.CurrentHealth,authority.MaxHealth
 if not finite(c)or not finite(m)or m<=0 or m>1000000 or c<0 or c>m then return nil end
 local fraction=c/m
 return {Fraction=fraction,Text=string.format("%.0f%%",fraction*100),Band=if fraction<.25 then "Low"elseif fraction<.6 then "Attention"else "Good"}
end
-- Input list is the existing *already visible* exhibit presentation only.
-- No target discovery, raycast, spatial selection, distance sorting or scan.
-- Bound work to existing 6 mobile/12 desktop visible-specimen budget.
function R.build(current,visibleRows,displayNames,healthByVisualKey,options)
 local scope=R.scope(current);local opts=if type(options)=="table"then options else {}
 if opts.Enabled~=true or opts.StreamReady~=true or not scope or type(visibleRows)~="table"then return {},nil end
 local cap=if opts.Mobile==true then 6 else 12
 local out={};local seen={}
 for i=1,math.min(#visibleRows,cap)do
  local row=visibleRows[i]
  if rowIdentity(row)and row.Visible==true and R.same(R.scope(row),scope)and not seen[row.VisualKey]then
   seen[row.VisualKey]=true
   local label=if type(displayNames)=="table"then displayNames[row.SpeciesId]else nil
   -- Species names are from caller's current canonical aquarium catalogue.
   if type(label)=="string"and #label>0 and #label<=64 and utf8.len(label)~=nil then
    local detail=status(row);local health=nil
    if opts.CareHealthEnabled==true and type(healthByVisualKey)=="table"then health=R.readCareHealth(healthByVisualKey[row.VisualKey],scope,row,true)end
    -- Unknown health isn't healthy; no placeholder numerical bar or fake fill.
    if detail~=nil or health~=nil then
     table.insert(out,{VisualKey=row.VisualKey,SpeciesId=row.SpeciesId,Name=label,Status=detail,Health=health})
    end
   end
  end
 end
 return out,scope
end
return R
