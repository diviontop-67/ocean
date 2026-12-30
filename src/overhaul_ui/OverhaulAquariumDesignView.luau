--!nonstrict
-- Compact dedicated local aquarium design surface. No shared HUD change,
-- no native boot, no action/economy remotes. The authenticated adapter opens
-- current-floor snapshots and supplies true floor-local point projection.
local Theme=require(script.Parent.OverhaulUITheme)
local Controller=require(script.Parent.OverhaulAquariumDesignController)
local P=Theme.Colors
local View={};View.__index=View
local function finite(n)return type(n)=="number"and n==n and n~=math.huge and n~=-math.huge end
local function put(o,k,v)if o[k]~=v then o[k]=v end end
local function place(o,x,y,w,h)
 put(o,"Position",UDim2.fromOffset(x,y));put(o,"Size",UDim2.fromOffset(w,h))
end
local function text(parent,name,stringValue,size,color,bold)
 local o=Theme.label(parent,stringValue,size,{Name=name,Bold=bold,Color=color,Wrap=true})
 o.RichText=false;o.Font=if bold then Enum.Font.GothamBlack else Enum.Font.GothamMedium
 o.Active=false;o.Selectable=false;o.Interactable=false;return o
end
local function button(parent,name,label,style,fn)
 return Theme.button(parent,name,label,style,nil,fn)
end
local function extra(value)return if finite(value)then math.clamp(math.floor(value),0,12)else 0 end
local function exactKey(o)return o.ObjectId.."\0"..o.AssetId end
local function optionKeys(options,kind)
 local keys={kind}
 for _,o in ipairs(options)do if o.Kind==kind then table.insert(keys,table.concat({o.ObjectId,o.AssetId,o.Name,tostring(o.Movable),tostring(o.BlockReason),tostring(o.ReservationOnly)},"\0"))end end
 return table.concat(keys,"\1")
end
function View.new(parent,deps,options)
 assert(parent~=nil,"Design parent required");deps=deps or {};options=options or {}
 local root=Theme.panel(parent,"AquariumInteriorDesign","solid");root.Visible=false;root.ClipsDescendants=true
 root.Active=false;root.Selectable=false;root.Interactable=true
 local self=setmetatable({Object=root,Rows={},RowsKey=nil,Kind="Tank",ViewState=nil,Destroyed=false,LayoutReady=false,LayoutKey=nil,Extra=0},View)
 self.Title=text(root,"DesignFloorTitle","DESIGN FLOOR",22,P.White,true)
 self.Close=button(root,"CloseDesign","X","dark",function()self:close()end)
 self.Tanks=button(root,"DesignTanks","TANKS","primary",function()self:setKind("Tank")end)
 self.Decor=button(root,"DesignDecor","DECOR","hud",function()self:setKind("Decoration")end)
 self.List=Theme.scroller(root,"OwnedCompatibleOptions",{X=8,Y=98,W=302,H=172});self.List.CanvasPosition=Vector2.zero
 self.Empty=text(root,"EmptyDesignOptions","No items available on this floor.",15,P.HudMuted,false);self.Empty.Visible=false
 self.Status=text(root,"DesignAuthoritativeStatus","Choose an item to begin.",16,P.HudText,true)
 self.Count=text(root,"StagedChangeCount","",13,P.HudMuted,false)
 self.Rotate=button(root,"RotateDesign90","ROTATE","hud",function()self.Controller:rotate(1)end)
 self.Cancel=button(root,"CancelDesignDraft","CANCEL","dark",function()self.Controller:cancel()end)
 self.Apply=button(root,"ApplyDesignLayout","APPLY","primary",function()
  local s=self.ViewState;if not s then return end
  if s.NeedsRefresh then self.Controller:refresh()
  elseif s.Status=="PreviewUnavailable"then self.Controller:retry()
  elseif s.CanCommit then self.Controller:commit()end
 end)
 local adapters=table.clone(deps)
 local caller=deps.OnChanged
 adapters.OnChanged=function(state)
  self:render(state)
  if type(caller)=="function"then caller(state)end
 end
 self.Controller=Controller.new(adapters)
 if options.SafeRect then self:layout(options.SafeRect,options.Touch==true,options.TextExtra)end -- require the actual safe viewport before revealing this independent surface
 return self
end
-- Explicit responsive layout from the existing authorized safe-area adapter.
-- Touch landscape uses a compact side dock so the world remains visible;
-- desktop uses a left-hand panel with a taller list.
-- Every interactive target is >=44px; a tiny impossible viewport withholds
-- the panel rather than clipping controls or capturing world interaction.
function View:layout(safe,touch,textExtra)
 if self.Destroyed then return false end
 if type(safe)~="table"or not finite(safe.X)or not finite(safe.Y)or not finite(safe.W)or not finite(safe.H)or safe.W<274 or safe.H<260 or safe.W>100000 or safe.H>100000 or math.abs(safe.X)>100000 or math.abs(safe.Y)>100000 then
  self.LayoutReady=false;put(self.Object,"Visible",false);return false
 end
 local add=extra(textExtra==nil and Theme.textExtra()or textExtra)
 local w,h,x,y
 if touch and safe.W>=600 then
  w=math.min(335,math.floor(safe.W*.45),math.floor(safe.W-16));h=math.min(math.floor(safe.H-16),350+add*2)
  x=math.floor(safe.X+8);y=math.floor(safe.Y+(safe.H-h)/2)
 else
  w=math.min(338,math.floor(safe.W-16));h=math.min(math.floor(safe.H-16),440+add*2)
  x=math.floor(safe.X+8);y=math.floor(safe.Y+(safe.H-h)/2)
 end
 local rowH=44+math.min(add,6)*2
 local headerH=44+math.min(add,4)
 local tabY=headerH+3;local listY=tabY+49
 local statusH=36+math.min(add,6)*2
 local countH=if h>=330 then 18 else 0
 local statusY=h-54-statusH-countH
 local listH=statusY-listY-5
 if listH<rowH then self.LayoutReady=false;put(self.Object,"Visible",false);return false end
 local key=table.concat({x,y,w,h,add,tostring(touch)},"|")
 self.LayoutReady=true
 if self.LayoutKey~=key then
  self.LayoutKey=key;self.Extra=add;self.RowHeight=rowH;self.ContentWidth=w-16;self.PanelHeight=h;self.ShowCount=countH>0
  place(self.Object,x,y,w,h)
  place(self.Title,12,6,w-66,headerH-6);put(self.Title,"TextSize",22+add)
  place(self.Close.Object,w-51,5,44,44);put(self.Close.Text,"TextSize",18+math.min(add,4))
  local tw=math.floor((w-21)/2)
  place(self.Tanks.Object,8,tabY,tw,44);place(self.Decor.Object,13+tw,tabY,w-21-tw,44)
  put(self.Tanks.Text,"TextSize",15+add);put(self.Decor.Text,"TextSize",15+add)
  place(self.List,8,listY,w-16,listH);self.List:SetAttribute("ContentWidth",w-16)
  place(self.Empty,15,listY,w-30,listH);put(self.Empty,"TextSize",15+add)
  place(self.Status,12,statusY,w-24,statusH);put(self.Status,"TextSize",14+math.floor(add*.4))
  place(self.Count,12,h-72,w-24,countH);put(self.Count,"TextSize",13+math.min(add,4));put(self.Count,"Visible",self.ShowCount)
  local bw=math.floor((w-26)/3)
  place(self.Rotate.Object,8,h-49,bw,44);place(self.Cancel.Object,13+bw,h-49,bw,44);place(self.Apply.Object,18+2*bw,h-49,w-26-2*bw,44)
  for _,b in ipairs({self.Rotate,self.Cancel,self.Apply})do put(b.Text,"TextSize",14+math.min(add,6))end
  self.RowsKey=nil
  if self.ViewState then self:render(self.ViewState)end
 end
 put(self.Object,"Visible",self.ViewState~=nil and self.ViewState.Opened)
 return true
end
function View:setKind(kind)
 if self.Destroyed or (kind~="Tank"and kind~="Decoration")or self.Kind==kind then return false end
 self.Kind=kind;self.RowsKey=nil
 if self.ViewState then self:render(self.ViewState)end
 return true
end
function View:buildRows(state)
 local key=optionKeys(state.Options,self.Kind).."|"..tostring(self.RowHeight).."|"..tostring(self.ContentWidth)
 if key==self.RowsKey then return end
 self.RowsKey=key
 for _,r in ipairs(self.Rows)do r.Button.Object:Destroy()end
 self.Rows={}
 self.List.CanvasPosition=Vector2.zero
 for _,o in ipairs(state.Options)do
  if o.Kind==self.Kind then
   -- Clickable locked/occupied rows let the owner see the real reason;
   -- selecting them never dispatches a placement request.
   local label=o.Name
   if o.ReservationOnly then label=label.."\nFUTURE SPACE"
   elseif not o.Movable then label=label.."\nFIXED / OCCUPIED"end
   local capturedObject,capturedAsset=o.ObjectId,o.AssetId
   local b=button(self.List,"DesignOption_"..tostring(#self.Rows+1),label,"hud",function()
    self.Controller:select(capturedObject,capturedAsset)
   end)
   b.Object.LayoutOrder=#self.Rows+1;b.Object.Size=UDim2.new(1,-4,0,self.RowHeight or 50)
   b.Text.TextSize=if o.ReservationOnly or not o.Movable then 14+math.min(self.Extra,6)else 16+math.min(self.Extra,8)
   table.insert(self.Rows,{Option=o,Button=b,Label=label,Key=exactKey(o)})
  end
 end
 put(self.Empty,"Visible",#self.Rows==0)
end
function View:render(state)
 if self.Destroyed then return end
 self.ViewState=state
 put(self.Object,"Visible",state.Opened and self.LayoutReady)
 if not state.Opened or not self.LayoutReady then return end
 if state.FloorId then put(self.Title,"Text","DESIGN  FLOOR "..state.FloorId:sub(3,3))end
 put(self.Status,"Text",state.StatusText)
 local color=if state.Status=="PreviewValid"or state.Status=="ReadyToApply"then P.Mint elseif state.Status=="PlacementPending"then P.Gold elseif state.NeedsRefresh or(state.Ghost and state.Ghost.State=="Invalid")then P.Coral else P.HudText
 put(self.Status,"TextColor3",color)
 local count=if state.DraftCount>0 then (tostring(state.DraftCount)..(if state.DraftCount==1 then" change"else" changes"))else""
 if state.Selected and state.Selected.ReservationOnly then count=if count~=""then count.."  ·  FUTURE SPACE"else"FUTURE SPACE — NOT BUILT"end
 if state.GhostMode=="OwnedFootprintFallback" then count=if count~=""then count.."  ·  FOOTPRINT PREVIEW"else"FOOTPRINT PREVIEW"end
 put(self.Count,"Text",count)
 put(self.Count,"Visible",self.ShowCount and count~="")
 self.Tanks:set("TANKS",state.CanEdit,if self.Kind=="Tank"then"primary"else"hud")
 self.Decor:set("DECOR",state.CanEdit,if self.Kind=="Decoration"then"primary"else"hud")
 self:buildRows(state)
 local selected=state.Selected and exactKey(state.Selected)or nil
 for _,row in ipairs(self.Rows)do
  local style=if row.Key==selected then"primary"elseif row.Option.Movable then"hud"else"dark"
  row.Button:set(row.Label,state.CanEdit,style)
 end
 self.Rotate:set("ROTATE",state.CanRotate,"hud")
 self.Cancel:set("CANCEL",not state.CommitPending and state.DraftCount>0 or(not state.CommitPending and state.Selected~=nil),"dark")
 local refresh=state.NeedsRefresh;local retry=state.Status=="PreviewUnavailable"and state.DraftCount>0 and state.CanEdit
 local applyLabel=if state.RefreshPending then"REFRESHING"elseif refresh then"REFRESH"elseif retry then"RETRY"elseif state.CommitPending then"SAVING"else"APPLY"
 self.Apply:set(applyLabel,(refresh and not state.RefreshPending) or retry or state.CanCommit,if state.CanCommit then"primary"else"dark")
end
function View:open(snapshot,scope)
 if self.Destroyed then return false,"Destroyed"end
 return self.Controller:open(snapshot,scope)
end
function View:close()
 if self.Destroyed then return false end
 return self.Controller:close()
end
function View:PointAtLocalUnits(x,z)
 if self.Destroyed or not self.LayoutReady then return false end
 return self.Controller:point(x,z)
end
-- Called only by the owner aquarium's existing trusted input router, when
-- this panel is open. No global InputBegan connection or stealing of other
-- actions. Touch uses the same snapped PointAtLocalUnits entry as mouse.
function View:HandleWorldPoint(x,z,pointerKind,processed)
 if processed==true or(pointerKind~="Touch"and pointerKind~="Mouse"and pointerKind~="Gamepad")then return false end
 return self:PointAtLocalUnits(x,z)
end
function View:HandleDesktopKey(key,processed,textFocused,shift)
 if self.Destroyed or processed==true or textFocused==true or not self.ViewState or not self.ViewState.Opened or not self.LayoutReady then return false end
 if key=="R" and self.ViewState.CanRotate then return self.Controller:rotate(if shift==true then -1 else 1)
 elseif key=="Escape"then return self.Controller:cancel()
 elseif key=="Return"or key=="Enter"then if self.ViewState.CanCommit then return self.Controller:commit()end end
 return false
end
function View:Destroy()
 if self.Destroyed then return end
 self.Controller:Destroy();self.Destroyed=true;self.Object:Destroy()
end
return View
