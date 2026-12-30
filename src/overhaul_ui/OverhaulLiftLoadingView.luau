--!nonstrict
-- Presentation-only, optional loading chip for an actual pending floor stream.
-- To integrate, create the view in the already authorized local aquarium UI,
-- pass .SetLiftLoadingVisible as the lift client callback, and Destroy on teardown.
-- No automatic boot, remotes, RenderStepped, timers, progress guesses or gameplay.
local Rules=require(script.Parent.OverhaulLiftLoadingRules)
local Theme=require(script.Parent.OverhaulUITheme)
local P=Theme.Colors
local View={};View.__index=View
local function put(o,key,value)if o[key]~=value then o[key]=value end end
local function passive(o)
 if o:IsA("GuiObject")then
  put(o,"Active",false);put(o,"Selectable",false);put(o,"Interactable",false)
 end
end
local function label(parent,name,text,size,color,bold)
 local o=Theme.label(parent,text,size,{Name=name,Color=color,Bold=bold,Wrap=true})
 o.RichText=false;o.AutoLocalize=true;passive(o)
 return o
end
function View.new(parent,options)
 assert(parent~=nil,"Lift loading display parent required")
 options=options or {}
 local card=Theme.panel(parent,"AquariumLiftLoading","solid")
 card.Visible=false;card.ClipsDescendants=true
 passive(card)
 local badge=Theme.make("Frame",card,{Name="FloorMedallion",BackgroundColor3=P.HudBottom,BorderSizePixel=0,Active=false,Selectable=false,Interactable=false,ZIndex=5})
 Theme.round(badge,12);Theme.edge(badge,P.Gold,1.8,.08)
 local number=label(badge,"ActualDestinationNumber","",22,P.Gold,true)
 number.TextXAlignment=Enum.TextXAlignment.Center;number.Font=Enum.Font.GothamBlack
 local title=label(card,"LoadingTitle","Loading floor",18,P.White,true);title.Font=Enum.Font.GothamBlack
 local subtitle=label(card,"LoadingDetail","Preparing exhibits",14,P.HudMuted,false)
 -- This decorative stationary accent is not a bar or a progress indicator.
 local mark=Theme.make("Frame",card,{Name="StaticAccent",BackgroundColor3=P.Cyan,BorderSizePixel=0,ZIndex=5,Active=false,Selectable=false,Interactable=false})
 Theme.round(mark,2)
 local self=setmetatable({Object=card,Floor=number,Badge=badge,Title=title,Subtitle=subtitle,Mark=mark,
  State=Rules.new(),Destroyed=false,LayoutReady=false,LayoutKey=nil,Options=options},View)
 for _,node in ipairs(card:GetDescendants())do passive(node);if node:IsA("GuiObject")then node.ZIndex+=10 end end
 card.ZIndex+=10
 -- Exact callback signature, not a method needing an extra self argument.
 self.SetLiftLoadingVisible=function(visible,token,destFloor)
  return self:apply(visible,token,destFloor)
 end
 self.RetireLiftLoading=function(token)return self:retire(token)end
 if options.SafeRect~=nil then
  self:layout(options.SafeRect,options.Blocked,options.TextExtra)
 else
  -- Parent is an already safe local overlay surface. This default works while
  -- actual viewport bounds initialize; no full-screen blocker is created.
  self:defaultLayout(options.TextExtra)
 end
 return self
end
local function layoutKey(r)
 if not r then return "none"end
 local x=r.Rect
 return table.concat({x.X,x.Y,x.W,x.H,r.TitleSize,r.SubSize,r.TextExtra,tostring(r.Compact)},"|")
end
function View:style(r)
 local h=r.Rect.H
 local badgeSize=math.min(h-18,if r.Compact then 44+r.TextExtra else 50+r.TextExtra)
 local textX=badgeSize+23
 local textW=r.Rect.W-textX-9
 put(self.Badge,"Position",UDim2.fromOffset(9,math.floor((h-badgeSize)/2)))
 put(self.Badge,"Size",UDim2.fromOffset(badgeSize,badgeSize))
 put(self.Floor,"Position",UDim2.fromOffset(0,0));put(self.Floor,"Size",UDim2.fromScale(1,1));put(self.Floor,"TextSize",23+r.TextExtra)
 put(self.Mark,"Position",UDim2.fromOffset(badgeSize+16,13));put(self.Mark,"Size",UDim2.fromOffset(3,h-26))
 put(self.Title,"TextSize",r.TitleSize);put(self.Subtitle,"TextSize",r.SubSize)
 put(self.Title,"Position",UDim2.fromOffset(textX,if r.Compact then 5 else 7))
 put(self.Title,"Size",UDim2.fromOffset(textW,if r.Compact then h-10 else 26+r.TextExtra))
 put(self.Subtitle,"Position",UDim2.fromOffset(textX,34+r.TextExtra))
 put(self.Subtitle,"Size",UDim2.fromOffset(textW,h-40-r.TextExtra))
 put(self.Subtitle,"Visible",not r.Compact)
end
function View:sync()
 put(self.Object,"Visible",self.State.Visible and self.LayoutReady)
end
function View:defaultLayout(extra)
 if self.Destroyed then return false end
 extra=Rules.textExtra(extra==nil and Theme.textExtra() or extra)
 -- A fixed maximum widths with parent-relative safe centered placement. Use
 -- compact text and a single truthful line on small inherited viewport bounds.
 local h=54+extra*2
 put(self.Object,"AnchorPoint",Vector2.new(.5,.5))
 put(self.Object,"Position",UDim2.new(.5,0,.74,0))
 put(self.Object,"Size",UDim2.new(1,-24,0,h))
 local cap=self.Object:FindFirstChildOfClass("UISizeConstraint")
 if not cap then cap=Theme.make("UISizeConstraint",self.Object,{MaxSize=Vector2.new(320,h)})end
 put(cap,"MaxSize",Vector2.new(320,h))
 local r={Rect={W=320,H=h},Compact=true,TitleSize=16+extra,SubSize=14+extra,TextExtra=extra}
 self:style(r)
 -- Default labels remain parent-relative rather than assuming parent width 320.
 local labelX=self.Title.Position.X.Offset
 put(self.Title,"Size",UDim2.new(1,-labelX-9,0,h-10))
 self.LayoutKey="default|"..tostring(extra)
 self.LayoutReady=true;self:sync();return true
end
function View:layout(safe,blocked,extra)
 if self.Destroyed then return false end
 local r=Rules.layout(safe,blocked,extra==nil and Theme.textExtra() or extra)
 local key=layoutKey(r)
 if self.LayoutKey~=key then
  self.LayoutKey=key
  if r then
   local cap=self.Object:FindFirstChildOfClass("UISizeConstraint")
   if cap then cap:Destroy()end
   put(self.Object,"AnchorPoint",Vector2.new(0,0))
   put(self.Object,"Position",UDim2.fromOffset(r.Rect.X,r.Rect.Y))
   put(self.Object,"Size",UDim2.fromOffset(r.Rect.W,r.Rect.H))
   self:style(r)
  end
 end
 self.LayoutReady=r~=nil;self:sync()
 return self.LayoutReady
end
function View:apply(visible,token,destFloor)
 if self.Destroyed then return false,"Destroyed"end
 local ok,changed,reason=Rules.apply(self.State,visible,token,destFloor)
 if not ok then return false,reason end
 if changed and self.State.Visible then
  put(self.Floor,"Text",Rules.floorNumber(self.State.Floor) or "")
 end
 self:sync()
 return true
end
function View:retire(token)
 if self.Destroyed then return false end
 local ok=Rules.retire(self.State,token)
 if ok then self:sync()end
 return ok
end
function View:Destroy()
 if self.Destroyed then return end
 self.Destroyed=true;self.LayoutReady=false;self.State.Visible=false
 self.Object:Destroy()
end
return View
