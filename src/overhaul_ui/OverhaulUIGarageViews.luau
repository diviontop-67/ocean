--!nonstrict
-- Exact owner loadout presentation for the existing vehicle-centered Garage.
-- This does not authorize gear changes, alter energy or create equipment.
local G={}
local gearIcons={BubbleRepeater=true,SonicDisruptor=true,TetherHarpoon=true,ArcLance=true}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function whole(n)return finite(n) and n>=0 and n%1==0 end
local function acceptedItem(gear,frameId,slot,id)
 if type(id)~='string'or id==''or type(gear.Inventory)~='table'then return nil end
 local item=gear.Inventory[id]
 if type(item)~='table' or item.ItemId~=id or not gearIcons[item.WeaponId] or type(item.Name)~='string' or item.Name==''or not whole(item.Level)or item.Level<1 or not whole(item.EnergyCost) then return nil end
 if item.EquippedFrameId~=frameId or item.EquippedSlot~=slot then return nil end
 return item
end
-- Project actual accepted DTO without guessing an absent slot or energy.
-- Callers retain their existing mutation/merchant authorization paths.
function G.Project(gear,frameId)
 if type(gear)~='table'or type(frameId)~='string'or type(gear.Loadouts)~='table'then return nil end
 local load=gear.Loadouts[frameId];if type(load)~='table'then return nil end
 local state={FrameId=frameId,Slots={}}
 if whole(load.EnergyUsed)and whole(load.EnergyCapacity)and load.EnergyCapacity>0 then
  state.EnergyUsed=load.EnergyUsed;state.EnergyCapacity=load.EnergyCapacity
  state.EnergyValid=load.Valid==true and load.EnergyUsed<=load.EnergyCapacity
 end
 for i=1,2 do
  local id=load['Slot'..i];local item=acceptedItem(gear,frameId,i,id)
  local row={Slot=i,State=if id==nil then 'Empty' elseif item then 'Equipped' else 'Unavailable',ItemId=id,Icon=if item then item.WeaponId else 'Weapon'..i}
  if item then row.Name=item.Name;row.Level=item.Level;row.EnergyCost=item.EnergyCost end
  state.Slots[i]=row
 end
 return state
end
local function fit(label,width,base,minimum)
 local lines={};for line in string.gmatch(label.Text,'[^\n]+')do table.insert(lines,line)end
 local size=base
 local function measure(line,n)
  local widthEstimate=0
  for _,cp in utf8.codes(line)do widthEstimate+=if cp==32 or cp==183 or cp==46 or cp==47 then .36 elseif cp==73 or cp==105 or cp==108 then .38 elseif cp==77 or cp==87 or cp==109 or cp==119 then .86 else .64 end
  local ok,b=pcall(function()return game:GetService('TextService'):GetTextSize(line,n,label.Font,Vector2.new(4096,4096))end)
  return if ok and typeof(b)=='Vector2' and b.X>0 then b.X else widthEstimate*n
 end
 while size>minimum do
  local fits=true;for _,line in ipairs(lines)do if measure(line,size)>width-1 then fits=false;break end end
  if fits then break end;size-=1
 end
 label.TextSize=size
end
local function lbl(T,parent,name,value,rect,size,color,minimum)
 local l=T.label(parent,value,size,{Name=name,Bold=true,Color=color,Z=parent.ZIndex+3});l.Font=Enum.Font.GothamBold
 l.TextWrapped=false;l.TextTruncate=Enum.TextTruncate.None;T.place(l,rect);fit(l,rect.W,size,minimum or 10);return l
end
local function inactive(T,box,name,selected)
 local f=T.make('Frame',box,{Name=name,BackgroundColor3=T.Colors.HudBottom,BackgroundTransparency=.08,BorderSizePixel=0,ZIndex=5,Active=false,Selectable=false,Interactable=false})
 T.round(f,8);T.edge(f,if selected then T.Colors.Gold else T.Colors.HudEdge,if selected then 2.4 else 1.35,.14);return f
end
-- Build one responsive card using the approved original illustrated gear art.
-- opts.Mode='Select' (gear specialist only), 'Summary' or 'Compact'. Select
-- invokes only OnSelect(slot); equip/purchase/remove remain caller guarded.
-- No input from this helper is sent to the server. Read-only cards are passive.
function G.BuildLoadout(parent,T,gear,frameId,opts)
 opts=opts or {};local view=G.Project(gear,frameId);if not view then return nil end
 local mode=if opts.Mode=='Select' then 'Select' elseif opts.Mode=='Compact' then 'Compact' else 'Summary'
 local selectMode=mode=='Select' and type(opts.OnSelect)=='function'
 local selected=if opts.SelectedSlot==2 then 2 else 1
 local width=parent:GetAttribute('ContentWidth') or 400
 if not finite(width)then width=400 end
 -- ContentWidth is the scroll viewport, not the inner UIListLayout lane.
 -- Match its actual UIPadding (including the Theme's scrollbar-side inset)
 -- before computing the card's fixed pixel children. The card itself has
 -- a two-pixel horizontal offset, so its interior must match that width.
 local padding=parent:FindFirstChildOfClass('UIPadding')
 if padding then
  local left,right=padding.PaddingLeft,padding.PaddingRight
  width-=math.max(0,left.Scale*width+left.Offset)+math.max(0,right.Scale*width+right.Offset)
 end
 width=math.floor(width-2)
 if width<142 then return nil end -- transient unusably narrow view, no overflow
 local P=T.Colors;local extra=math.clamp(T.textExtra(),0,8)
 -- The two detailed slots need sufficient room for genuine gear names. Do
 -- not squeeze long names into narrow side-by-side mobile tiles.
 local columns=if width>=360 and extra<=3 then 2 else 1
 local inset,gap=8,7;local slotW=math.floor((width-2*inset-(columns-1)*gap)/columns)
 local slotH=if mode=='Compact'then 62+extra*2 else 74+extra*2
 local top=54+extra;local height=top+math.ceil(2/columns)*(slotH+gap)-gap+inset
 local cardName=if mode=='Select'then 'EnergyBudget' elseif mode=='Compact'then 'CompactLoadout'else 'LoadoutEnergy'
 local box=T.panel(parent,cardName,'solid');box.Size=UDim2.new(1,-2,0,height);box.LayoutOrder=#parent:GetChildren()
 box:SetAttribute('GarageDetail',true);box:SetAttribute('TT_GarageLoadoutMode',mode)
 local energyLabel=if view.EnergyUsed~=nil then (tostring(view.EnergyUsed)..' / '..tostring(view.EnergyCapacity))else '—'
 local tone=if view.EnergyUsed==nil then P.Steel elseif view.EnergyValid then P.Cyan else P.Coral
 -- Separate real label and numeric lane: narrow panes cannot truncate the
 -- capacity denominator, even in larger accessibility text modes.
 local valueW=math.min(82,math.max(53,math.floor(width*.30)))
 local titleW=math.max(1,width-24-valueW-4)
 local title=lbl(T,box,'EnergyTitle','GEAR ENERGY',{X=12,Y=5,W=titleW,H=26+extra},16+math.min(extra,2),P.White,10);title.Font=Enum.Font.GothamBlack;fit(title,titleW,16+math.min(extra,2),10)
 local numeric=lbl(T,box,'EnergyValue',energyLabel,{X=width-12-valueW,Y=5,W=valueW,H=26+extra},18+math.min(extra,2),tone,12);numeric.Font=Enum.Font.GothamBlack;numeric.TextXAlignment=Enum.TextXAlignment.Right;fit(numeric,valueW,18+math.min(extra,2),12)
 local bar=T.bar(box,'Capacity',tone,9);bar.Object.Position=UDim2.fromOffset(12,35+extra);bar.Object.Size=UDim2.fromOffset(width-24,9)
 bar:set(if view.EnergyUsed~=nil then math.clamp(view.EnergyUsed/view.EnergyCapacity,0,1)else 0,tone)
 local result={Object=box,View=view,SlotButtons={},SlotCards={},Energy=bar,Mode=mode,Columns=columns}
 for i,row in ipairs(view.Slots)do
  local x=inset+((i-1)%columns)*(slotW+gap);local y=top+math.floor((i-1)/columns)*(slotH+gap)
  local active=selectMode and i==selected
  local itemText=if row.State=='Equipped' then row.Name..'\nLV '..tostring(row.Level)..' · '..tostring(row.EnergyCost)..'E' elseif row.State=='Empty'then 'Empty slot'else 'Equipment unavailable'
  local name=if mode=='Select'then 'Slot_'..i elseif mode=='Compact'then 'PreviewSlot_'..i else 'EquippedSlot_'..i
  local slot,icon,bodyText
  if selectMode then
   local button=T.button(box,name,itemText,if active then 'primary'else 'hud',row.Icon,function()opts.OnSelect(i)end)
   slot,icon,bodyText=button.Object,button.Icon,button.Text
   button:set(itemText,true,if active then 'primary'else 'hud')
   button.Edge.Color=if active then P.Gold else P.HudEdge;button.Edge.Thickness=if active then 3 else 1.6
   if not active and row.State~='Equipped' then button.Gradient.Color=ColorSequence.new(P.SteelDark,P.HudBottom)end
   result.SlotButtons[i]=button.Object
  else
   slot=inactive(T,box,name,false);icon=T.icon(slot,row.Icon,if row.State=='Equipped'then P.White else P.Steel)
   bodyText=T.label(slot,itemText,14,{Name='SlotDetails',Bold=true,Color=if row.State=='Equipped'then P.White else P.Muted,Z=9})
  end
  T.place(slot,{X=x,Y=y,W=slotW,H=slotH});slot:SetAttribute('TT_GarageSlot',i);slot:SetAttribute('TT_GarageSlotState',row.State)
  slot:SetAttribute('TT_GarageSlotSelected',active)
  local ico=math.min(42,slotH-18);T.place(icon,{X=7,Y=math.floor((slotH-ico)/2),W=ico,H=ico})
  if row.State~='Equipped'then icon:SetAttribute('TT_GarageEmptyGlyph',true)end
  local left=ico+13;local lane=math.max(1,slotW-left-7)
  local slotTitle='SLOT '..i..(if active then ' · SELECTED'else '')
  lbl(T,slot,'SlotNumber',slotTitle,{X=left,Y=4,W=lane,H=18+extra},12+math.min(extra,2),if active then P.Gold else P.HudText,10)
  T.place(bodyText,{X=left,Y=24+extra,W=lane,H=slotH-28-extra});bodyText.Font=Enum.Font.GothamBlack;bodyText.TextWrapped=false;bodyText.TextTruncate=Enum.TextTruncate.None;bodyText.TextXAlignment=Enum.TextXAlignment.Left
  fit(bodyText,lane,15+math.min(extra,2),10)
  result.SlotCards[i]={Object=slot,Icon=icon,Text=bodyText,Row=row}
 end
 return result
end
return G
