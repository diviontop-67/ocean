--!nonstrict
-- A single nonblocking, confirmed catch-delivery card. All displayed values
-- come from the validated dock receipt; no reward, inventory action or claim.
local Rules=require(script.Parent.OverhaulDockReceiptRules)
local Theme=require(script.Parent.OverhaulUITheme)
local P=Theme.Colors
local GuiService=game:GetService("GuiService")
local View={};View.__index=View
local function visible(o,on)if o.Visible~=(on==true)then o.Visible=on==true end end
local function put(o,key,value)if o[key]~=value then o[key]=value end end
local function line(parent,name,text,size,color)
 local t=Theme.label(parent,text,size,{Name=name,Color=color,Bold=true,Wrap=true})
 t.TextStrokeColor3=P.Outline;t.TextStrokeTransparency=.05;t.TextXAlignment=Enum.TextXAlignment.Left
 return t
end
local function bindBox(label,x,y,w,h,sz)
 put(label,"Position",UDim2.fromOffset(x,y));put(label,"Size",UDim2.fromOffset(w,h));put(label,"TextSize",sz)
end
local function defaults(layout)
 local blocked={}
 for _,name in ipairs({"Wallet","Index","More","Map","Region","Objective","Primary"})do if layout[name]then blocked[#blocked+1]=layout[name]end end
 if layout.Mode=="Aquarium"then
  if layout.Visitor then blocked[#blocked+1]=layout.Visitor end
  for _,r in pairs(layout.Tabs or {})do blocked[#blocked+1]=r end
 end
 return blocked
end
function View.new(parent,actions)
 actions=actions or {}
 local card=Theme.panel(parent,"DockResultCard","solid");card.Visible=false;card.Active=false;card.Selectable=false
 local icon=Theme.icon(card,"Cargo",P.Mint)
 local title=line(card,"Title","",19,P.Mint);title.Font=Enum.Font.GothamBlack
 local count=line(card,"CatchTotal","",17,P.White)
 local mass=line(card,"StoredMass","",14,P.HudMuted)
 local bonus=line(card,"ActualApexReward","",14,P.Gold)
 local self=setmetatable({Object=card,Icon=icon,Title=title,Count=count,Mass=mass,Bonus=bonus,Actions=actions},View)
 local go=Theme.button(card,"GuideAquarium","VIEW CATCH","primary",nil,function()
  local v=self.Data;if self.Object.Visible and v and type(actions.GoAquarium)=="function"then actions.GoAquarium(v.PlotId,v.ReceiptId)end
 end)
 local close=Theme.button(card,"DismissCatch","X","dark",nil,function()
  local v=self.Data;if self.Object.Visible and v and type(actions.Dismiss)=="function"then actions.Dismiss(v.ReceiptId)end
 end)
 self.Go=go;self.Close=close
 for _,node in ipairs(card:GetDescendants())do if node:IsA("GuiObject")then node.ZIndex+=7 end end
 card.ZIndex+=7
 return self
end
function View:hide()
 if self.Object.Visible then
  pcall(function()local selected=GuiService.SelectedObject;if selected and selected:IsDescendantOf(self.Object)then GuiService.SelectedObject=nil end end)
 end
 self.Data=nil;visible(self.Object,false)
end
function View:apply(data,layout,blocked,comfort)
 if type(data)~="table"or type(data.ReceiptId)~="string"or (data.Title~="CATCH DELIVERED"and data.Title~="CARGO RECOVERED"and data.Title~="NEW DISCOVERY")or type(data.CountText)~="string"or type(data.MassText)~="string"or type(layout)~="table"or type(layout.Safe)~="table"then self:hide();return false end
 comfort=comfort or {};blocked=blocked or defaults(layout)
 local extra=if type(comfort.TextExtra)=="number"then comfort.TextExtra else Theme.textExtra()
 local scale=comfort.HudScale or 1
 local keys={tostring(data.BossReward),tostring(extra),tostring(scale),tostring(layout.Safe.X),tostring(layout.Safe.Y),tostring(layout.Safe.W),tostring(layout.Safe.H)}
 local obstacles={}
 for _,b in ipairs(blocked)do obstacles[#obstacles+1]=tostring(b.X)..","..tostring(b.Y)..","..tostring(b.W)..","..tostring(b.H)end
 table.sort(obstacles);for _,o in ipairs(obstacles)do keys[#keys+1]=o end
 local key=table.concat(keys,"|")
 if self.LayoutKey~=key then self.LayoutKey=key;self.Placed=Rules.cardLayout(layout.Safe,blocked,extra,data.BossReward,scale)end
 local placed=self.Placed
 if not placed then self:hide();return false end
 local r=placed.Rect;local w=r.W
 local first=self.PresentedReceiptId~=data.ReceiptId
 self.PresentedReceiptId=data.ReceiptId
 self.Data=data
 if self.Rect~=r then
  self.Rect=r;Theme.place(self.Object,r)
  put(self.Icon,"Position",UDim2.fromOffset(9,11));put(self.Icon,"Size",UDim2.fromOffset(29,29))
  local hasRoute=type(self.Actions.GoAquarium)=="function"
  if placed.Banner then
   local details=placed.DetailsWidth;local actionX=details+5;local actionWidth=w-actionX-8
   put(self.Icon,"Position",UDim2.fromOffset(9,8));put(self.Icon,"Size",UDim2.fromOffset(25,25))
   bindBox(self.Title,39,5,details-46,28,18+math.min(2,placed.Add))
   bindBox(self.Count,10,33,details-20,23,16+math.min(2,placed.Add))
   bindBox(self.Mass,10,56,details-20,29,14+math.min(2,placed.Add))
   bindBox(self.Bonus,actionX,4,actionWidth,36,14+math.min(2,placed.Add))
   if hasRoute then
    Theme.place(self.Go.Object,{X=actionX,Y=placed.ButtonY,W=actionWidth-49,H=44})
    Theme.place(self.Close.Object,{X=w-52,Y=placed.ButtonY,W=44,H=44})
   else Theme.place(self.Close.Object,{X=actionX,Y=placed.ButtonY,W=actionWidth,H=44})end
   self.Go.Text.TextSize=14
  else
   local top=8
   bindBox(self.Title,44,top,w-54,placed.Header,if w<=232 then 16+math.min(1,placed.Add)else 18+math.min(3,placed.Add))
   top+=placed.Header
   bindBox(self.Count,12,top,w-24,placed.CountH,if w<=232 then 16+math.min(2,placed.Add)else 17+math.min(3,placed.Add))
   top+=placed.CountH
   bindBox(self.Mass,12,top,w-24,placed.MassH,14+math.min(3,placed.Add))
   top+=placed.MassH
   bindBox(self.Bonus,12,top,w-24,placed.RewardH,14+math.min(if w<=232 then 1 else 3,placed.Add))
   if hasRoute then
    Theme.place(self.Go.Object,{X=9,Y=placed.ButtonY,W=w-68,H=44})
    Theme.place(self.Close.Object,{X=w-53,Y=placed.ButtonY,W=44,H=44})
   else Theme.place(self.Close.Object,{X=9,Y=placed.ButtonY,W=w-18,H=44})end
   self.Go.Text.TextSize=if w<225 then 13 else 15
  end
  self.Close.Text.TextSize=18
  visible(self.Go.Object,hasRoute)
 end
 local narrow=not placed.Banner and w<=232
 -- Forced two-line breaks preserve the entire true title and award in
 -- the narrow side lane, rather than depending on platform text wrapping.
 local title=if narrow then data.Title:gsub(" ","\n",1)else data.Title
 local bonus=data.BonusText or ""
 if narrow and data.BossReward and type(data.TrophyTitle)=="string"and type(data.CoinsAwarded)=="number"then
  bonus=data.TrophyTitle..(if data.CoinsAwarded>0 then "\n+"..Rules.coinText(data.CoinsAwarded).." Coins"else "")
 end
 put(self.Title,"Text",title)
 put(self.Count,"Text",data.CountText or "")
 put(self.Mass,"Text",data.MassText or "")
 put(self.Bonus,"Text",bonus)
 visible(self.Bonus,data.BossReward==true and data.BonusText~=nil)
 visible(self.Object,true)
 if first then Theme.pop(self.Object,"receipt",comfort.Reduced==true)end
 return true
end
function View:Destroy()
 self.Data=nil;self.Object:Destroy()
end
return View
