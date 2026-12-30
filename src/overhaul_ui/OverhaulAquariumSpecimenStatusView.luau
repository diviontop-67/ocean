--!nonstrict
-- Passive bounded aquarium status display, never a target indicator. Caller
-- supplies existing authorised aquarium visual Adornee map and restream scope.
-- No startup, render loop, signals, remote, selection, or gameplay mutation.
local Rules=require(script.Parent.OverhaulAquariumSpecimenStatusRules)
local V={};V.__index=V
local C={Background=Color3.fromRGB(12,26,29),White=Color3.fromRGB(244,249,245),Muted=Color3.fromRGB(217,231,221),Good=Color3.fromRGB(83,195,148),Attention=Color3.fromRGB(244,192,111),Low=Color3.fromRGB(235,117,104),Track=Color3.fromRGB(43,64,64)}
local function put(obj,k,v)if obj[k]~=v then obj[k]=v end end
local function make(class,parent,props)
 local o=Instance.new(class);for k,v in pairs(props)do o[k]=v end;o.Parent=parent;return o
end
local function text(parent,name,z,size)
 return make("TextLabel",parent,{Name=name,BackgroundTransparency=1,Text="",TextColor3=C.White,TextSize=size,Font=Enum.Font.GothamBold,TextWrapped=false,RichText=false,AutoLocalize=false,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Center,Active=false,Selectable=false,Interactable=false,ZIndex=z})
end
local function round(p,r)make("UICorner",p,{CornerRadius=UDim.new(0,r)})end
local function newSlot(parent)
 local g=make("BillboardGui",parent,{Name="AquariumSpecimenStatus",Size=UDim2.fromOffset(140,45),StudsOffsetWorldSpace=Vector3.new(0,.7,0),AlwaysOnTop=false,MaxDistance=24,Enabled=false,Active=false,ClipsDescendants=true,ResetOnSpawn=false,LightInfluence=0})
 local bg=make("Frame",g,{BackgroundColor3=C.Background,BackgroundTransparency=.12,BorderSizePixel=0,Size=UDim2.fromScale(1,1),Active=false,Selectable=false,Interactable=false});round(bg,10)
 local name=text(bg,"ActualSpeciesName",2,13);name.Size=UDim2.new(1,-8,0,18);name.Position=UDim2.fromOffset(4,1)
 local detail=text(bg,"ActualCareStatus",2,11);detail.TextColor3=C.Muted;detail.Size=UDim2.new(1,-8,0,16);detail.Position=UDim2.fromOffset(4,18)
 local track=make("Frame",bg,{Name="KnownCareHealthOnly",Position=UDim2.fromOffset(8,22),Size=UDim2.new(1,-16,0,10),BackgroundColor3=C.Track,ClipsDescendants=true,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,Visible=false});round(track,5)
 local fill=make("Frame",track,{Name="ActualHealthFraction",BackgroundColor3=C.Good,Size=UDim2.fromScale(0,1),BorderSizePixel=0,Active=false,Selectable=false,Interactable=false});round(fill,5)
 local percent=text(bg,"ActualHealthPercent",3,11);percent.Size=UDim2.new(1,-8,0,15);percent.Position=UDim2.fromOffset(4,32);percent.Visible=false
 return {Gui=g,Name=name,Detail=detail,Track=track,Fill=fill,Percent=percent,Key=nil}
end
local function hide(s)
 put(s.Gui,"Enabled",false);put(s.Gui,"Adornee",nil);s.Key=nil
end
function V.new(parent,options)
 assert(parent~=nil,"Aquarium status parent required")
 options=options or {};return setmetatable({Parent=parent,Options={Enabled=options.Enabled==true,Mobile=options.Mobile==true,CareHealthEnabled=options.CareHealthEnabled==true},Slots={},Destroyed=false,Context=nil,ContextToken=0},V)
end
function V:clear()
 if self.Destroyed then return end
 for _,s in ipairs(self.Slots)do hide(s)end
end
-- Caller sets a monotonically increasing local presentation epoch on actual
-- owner/floor/roster revision changes, before deferred visible-row updates.
-- Invalid/stale frames must not reopen a previous room after streaming.
function V:setContext(current,token)
 if self.Destroyed or type(token)~="number"or token~=token or token%1~=0 or token<1 or token>9007199254740991 or token<self.ContextToken then return false end
 local scope=Rules.scope(current)
 if token==self.ContextToken then return Rules.same(scope,self.Context)end
 self:clear();self.ContextToken=token;self.Context=scope;return scope~=nil
end
function V:update(current,visibleRows,displayNames,adornments,streamReady,careHealth,token)
 if self.Destroyed or token~=self.ContextToken or not Rules.same(Rules.scope(current),self.Context)then return false end
 local cfg={Enabled=self.Options.Enabled,Mobile=self.Options.Mobile,CareHealthEnabled=self.Options.CareHealthEnabled,StreamReady=streamReady==true}
 local items,scope=Rules.build(current,visibleRows,displayNames,careHealth,cfg)
 if not scope or type(adornments)~="table"then self:clear();return false end
 local used=0
 for _,row in ipairs(items)do
  local part=adornments[row.VisualKey]
  -- Exact previously admitted aquarium visual part/attachment. No Workspace
  -- search, identity inference, target acquisition, or placement of new parts.
  if typeof(part)=="Instance"and part.Parent~=nil and(part:IsA("BasePart")or part:IsA("Attachment"))then
   used+=1;local s=self.Slots[used]
   if not s then s=newSlot(self.Parent);self.Slots[used]=s end
   -- Clear before changing ownership/adornee. Repeated unchanged samples do no
   -- property writes and cannot create duplicate Gui objects.
   if s.Key~=row.VisualKey or s.Gui.Adornee~=part then hide(s);s.Key=row.VisualKey;put(s.Gui,"Adornee",part)end
   local h=row.Health
   put(s.Name,"Text",row.Name);put(s.Detail,"Text",row.Status or "");put(s.Detail,"Visible",row.Status~=nil)
   put(s.Gui,"Size",UDim2.fromOffset(140,if h and row.Status then 60 elseif h then 46 else 36))
   put(s.Track,"Visible",h~=nil);put(s.Percent,"Visible",h~=nil)
   if h then
    local yy=if row.Status then 36 else 20;put(s.Track,"Position",UDim2.fromOffset(8,yy));put(s.Percent,"Position",UDim2.fromOffset(4,yy+10))
    put(s.Fill,"Size",UDim2.fromScale(h.Fraction,1));put(s.Fill,"BackgroundColor3",C[h.Band]);put(s.Percent,"Text",h.Text)
   else
    put(s.Fill,"Size",UDim2.fromScale(0,1));put(s.Percent,"Text","")
   end
   put(s.Gui,"Enabled",true)
  end
 end
 for i=used+1,#self.Slots do hide(self.Slots[i])end
 return true,used
end
function V:destroy()
 if self.Destroyed then return end
 self:clear();self.Destroyed=true
 for _,s in ipairs(self.Slots)do s.Gui:Destroy()end;table.clear(self.Slots)
end
return V
