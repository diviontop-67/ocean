-- Exact production menu builders, row reconciliation, slider callbacks and
-- board projection under a native-shaped offline GUI/remote harness.
local rb=require("@lune/roblox")
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local V2,U2,UD,E=rb.Vector2,rb.UDim2,rb.UDim,rb.Enum
local n=0
local function check(v,msg)n+=1;assert(v,msg or tostring(n))end
local function signal()
 local o={Fns={}}
 function o:Connect(fn)table.insert(self.Fns,fn);return {Disconnect=function()end}end
 function o:Fire(...)for _,fn in ipairs(table.clone(self.Fns))do fn(...)end end
 return o
end
local GUI={SelectedObject=nil}
local UIS={InputBegan=signal(),InputChanged=signal(),InputEnded=signal(),WindowFocusReleased=signal()}
local signals={MouseEnter=true,MouseLeave=true,SelectionGained=true,SelectionLost=true,InputBegan=true,InputEnded=true,Activated=true}
local GUI_CLASSES={Frame=true,ScrollingFrame=true,TextLabel=true,TextButton=true,ImageLabel=true}
local methods={};local meta={}
function methods:IsA(class)return self.ClassName==class or class=="GuiObject"and GUI_CLASSES[self.ClassName]or class=="GuiButton"and self.ClassName=="TextButton"end
function methods:GetChildren()return table.clone(self.Children)end
function methods:FindFirstChild(name)for _,child in ipairs(self.Children)do if child.Name==name then return child end end end
function methods:FindFirstChildOfClass(class)for _,child in ipairs(self.Children)do if child.ClassName==class then return child end end end
function methods:IsDescendantOf(candidate)local p=self.Parent;while p do if p==candidate then return true end;p=p.Parent end;return false end
function methods:Destroy()
 if GUI.SelectedObject==self then GUI.SelectedObject=nil end
 for _,child in ipairs(self:GetChildren())do child:Destroy()end
 self.Parent=nil;self.Dead=true
end
meta.__index=function(t,k)
 if methods[k]then return methods[k]end
 if signals[k]then local sig=t.Signals[k];if not sig then sig=signal();t.Signals[k]=sig end;return sig end
 return t.Props[k]
end
meta.__newindex=function(t,k,v)
 if k=="Parent"then
  local old=t.Props.Parent;if old then for i,child in ipairs(old.Children)do if child==t then table.remove(old.Children,i);break end end end
  if v then table.insert(v.Children,t)end
 end
 t.Props[k]=v
end
local function instance(class)
 return setmetatable({ClassName=class,Children={},Signals={},Props={Name=class,Size=U2.new(),Position=U2.new(),AnchorPoint=V2.zero,AbsolutePosition=V2.zero,AbsoluteSize=V2.new(100,100),CanvasPosition=V2.zero,Visible=true,Selectable=true,Active=true}},meta)
end
local env={game={GetService=function()return {}end},Vector2=V2,UDim2=U2,UDim=UD,Enum=E,Color3=rb.Color3,Font=rb.Font,TweenInfo=rb.TweenInfo,Instance={new=instance},GuiService=GUI,UserInputService=UIS,TextService={GetTextSize=function(_,t,s)return V2.new(#t*s*.55,s)end},Workspace={},clamp=math.clamp,clamp01=function(x,d)return math.clamp(tonumber(x)or d,0,1)end,rosterCapacity=function()return 6 end}
local Theme=luau.load(fs.readFile("src/menu/MenuTheme.luau"),{environment=env})()
local source=fs.readFile("src/menu/MenuUI.luau")
local function chunk(a,b)
 local i=assert(source:find(a,1,true),a);local j=assert(source:find(b,i+#a,true),b);return source:sub(i,j-1)
end
local code=chunk("local function create(className","local function setTransparency")..
 chunk("local function ensureRowVisible","local function buildOptionButton")..
 chunk("local function measureTextWidth","-- Interface construction")..
 chunk("local function applyVoyageResponsive","local function applyResponsive")..
 "local Controller={}\n"..
 chunk("function Controller:_firstPageButton","function Controller:_setVoyageBusy")..
 chunk("function Controller:setInputLocked","function Controller:setContinueAvailable")..
 chunk("function Controller:_closePanel","function Controller:openSettings")..
 chunk("function Controller:_handleLobbyList","function Controller:_handleLobbyState")..
 chunk("function Controller:_renderInviteList","function Controller:_showInviteToast")..
 chunk("function Controller:_joinLobby","function Controller:_leaveLobby")..
 chunk("local function connectInput","-- Constructor")..
 -- Use the production viewport/board-projection calculations without building
 -- unrelated title art. The exact responsive voyage builder receives this.
 chunk("local function applyResponsive","local function targetPx")..
 "return layout end\nlocal function settingsLayout(self,layout)local elements=self.elements;local theme=self.Theme;local palette=theme.Palette;local mode=layout.mode;local portrait=layout.portrait;local uiScale=layout.uiScale;local touch=self._touch;\n"..
 chunk("local function targetPx","local optionGap = theme")..
 chunk("-- Panels ---------------------------------------------------------------","-- Match the projected 3D board tilt")..
 "\nend\nreturn {Controller=Controller,Build=buildVoyagePages,Layout=applyVoyageResponsive,Board=applyResponsive,Slider=makeSliderRow,Toggle=makeToggleRow,Cycle=makeCycleRow,SettingsLayout=settingsLayout,Connect=connectInput}"
local sourceApi=luau.load(code,{environment=env})()
local function fixture(touch)
 local me=setmetatable({Theme=Theme,Settings={ReducedMotion=true},assets={},_controls={},_navControls={},_rows={},_connections={},_touch=touch,_createCapacity=6,_createVisibility="InviteOnly",_inputLocked=false,_voyagePage="lobbies",player={UserId=7}}, {__index=sourceApi.Controller})
 local gui,board=instance("ScreenGui"),instance("Frame");board.Parent=gui
 me.gui=gui;me.elements={probe={AbsoluteSize=V2.new(844,390)}};me._orderedApis={}
 local calls={};local sinks={}
 for _,kind in ipairs({"JoinLobby","InvitePlayer","KickPlayer"} )do local k=kind;sinks[k]={FireServer=function(_,id)table.insert(calls,{k,id})end}end
 function me:_sound()end
 function me:_ensureVoyageRemotes()return sinks end
 function me:_setVoyageBusy(v)self._voyageBusy=v end
 function me:_showTeleportOverlay()end
 function me:_closeInvitePanel()self._invitePanelOpen=false;self:_refreshVoyageVisibility()end
 function me:_showVoyageError()error("unexpected route failure")end
 function me:_applyControlLock()
  for _,api in ipairs(self._voyageElements.dynamicButtons)do api.button.Selectable=api.button.Visible and not self._inputLocked end
 end
 function me:_setSelectionGroup()end
 function me:_isOwnedSelection(o)return o and o:IsDescendantOf(self.gui)end
 function me:_changeSetting(k,v)self.Settings[k]=v end
 local e=sourceApi.Build(me,board,gui)
 return me,e,gui,board,calls
end
local function layoutOf(me,projected,w,h)
 me.elements.probe.AbsoluteSize=V2.new(w,h)
 me._boardPlacement=if projected then {widthScale=.44,heightScale=.595,center=V2.new(.485,.392),rotation=0}else nil
 local layout=sourceApi.Board(me);sourceApi.Layout(me,layout,layout.mode);return layout
end
local function sizeOf(node,board,gui,layout)
 if node==board then return V2.new(layout.canvasW,layout.canvasH)end
 if node==gui then return layout.viewport end
 local parent=sizeOf(node.Parent,board,gui,layout)
 return V2.new(parent.X*node.Size.X.Scale+node.Size.X.Offset,parent.Y*node.Size.Y.Scale+node.Size.Y.Offset)
end
local function target(node,board,gui,layout,msg)
 local s=sizeOf(node,board,gui,layout)
 local scale=if node:IsDescendantOf(board)then layout.uiScale else 1
 check(s.X*scale>=43.999 and s.Y*scale>=43.999,string.format("%s actual %.1fx%.1f",msg,s.X*scale,s.Y*scale))
end
local function bottom(node,board,gui,layout)
 local h=sizeOf(node,board,gui,layout).Y
 return node.Position.Y.Scale*sizeOf(node.Parent,board,gui,layout).Y+node.Position.Y.Offset+(1-node.AnchorPoint.Y)*h
end
local function top(node,board,gui,layout)return bottom(node,board,gui,layout)-sizeOf(node,board,gui,layout).Y end
local lobbyList={{LobbyId="a",HostDisplayName="Captain A",Capacity=6,MemberCount=3,Joinable=true},{LobbyId="b",HostDisplayName="Captain B",Capacity=6,MemberCount=5,ReservedCount=1,OccupiedCount=6,Joinable=false,JoinReason="Full"}}
local inviteList={{UserId=9,DisplayName="Sailor A"},{UserId=10,DisplayName="Sailor B"}}
for _,dims in ipairs({{640,360},{720,320},{844,390},{1366,768},{320,590},{390,844}})do
 for _,projected in ipairs({false,true})do
  for _,inset in ipairs({V2.zero,V2.new(8,48)})do
   local me,e,gui,board=fixture(true)
   local layout=layoutOf(me,projected,dims[1]-inset.X,dims[2]-inset.Y)
   local function panel(kind)
    local frame=instance("Frame");frame.Size=U2.fromScale(1,1);frame.Parent=board
    local out={}
    for _,name in ipairs({"title","subtitle","divider","scroll","close","body"})do
     local item=instance(if name=="scroll"then "ScrollingFrame"elseif name=="close"then "TextButton"else "TextLabel")
     item.Parent=frame;item.AnchorPoint=if name=="scroll"then V2.new(.5,0)elseif name=="close"then V2.new(1,.5)else V2.new(.5,.5);out[name]=item
    end
    return out
   end
   me.elements.settings=panel("settings");me.elements.credits=panel("credits")
   local settings=me.elements.settings
   local slider=sourceApi.Slider(me,settings.scroll,"MusicVolume","Music",1)
   local toggle=sourceApi.Toggle(me,settings.scroll,"ReducedMotion","Reduced Motion",2)
   local cycle=sourceApi.Cycle(me,settings.scroll,"WaveSound","Wave Sound",{"Splash A","Splash B","Splash C"},3)
   sourceApi.SettingsLayout(me,layout)
   target(slider.track,board,gui,layout,"settings actual slider")
   target(toggle.button,board,gui,layout,"settings actual toggle")
   target(cycle.button,board,gui,layout,"settings actual cycle")
   for _,sheet in ipairs({settings,me.elements.credits})do
    target(sheet.close,board,gui,layout,"actual close")
    check(bottom(sheet.close,board,gui,layout)<=top(sheet.scroll,board,gui,layout),"short screen settings close never overlaps scroll")
   end
   check(sizeOf(slider.track,board,gui,layout).Y<=sizeOf(slider.controlArea,board,gui,layout).Y+.001,"slider tap region stays in its own row")
   me:_handleLobbyList(lobbyList)
   me._voyagePage="crew";me._invitePanelOpen=true;me:_renderInviteList(inviteList)
   local function t(o,m)target(o,board,gui,layout,m)end
   for _,page in pairs(e.buttons)do for _,api in ipairs(page)do t(api.button,api.button.Name)end end
   for _,slot in ipairs(e.crewSlots)do t(slot.kick.button,"Kick")end
   t(e.lobbyById.a.Api.button,"Join")
   for _,record in pairs(e.inviteByUser)do t(record.Api.button,"Invite")end
   t(e.inviteClose.button,"Invite close");t(e.inviteAccept.button,"Toast accept");t(e.inviteDecline.button,"Toast decline")
   for _,scroll in ipairs({e.chooseList,e.createRows,e.crewFlow,e.lobbiesScroll,e.inviteScroll})do
    check(scroll:IsA("ScrollingFrame")and scroll.ScrollingEnabled and scroll.ClipsDescendants,"actual bounded scroll")
    check(sizeOf(scroll,board,gui,layout).Y*layout.uiScale>=44,"reachable scroll physical height "..scroll.Name)
   end
   check(e.crewActions.Parent==e.pages.crew and bottom(e.crewFlow,board,gui,layout)<=top(e.crewActions,board,gui,layout),"fixed crew footer not clipped")
   check(bottom(e.createRows,board,gui,layout)<top(e.createActions,board,gui,layout),"fixed create footer not clipped")
   check(bottom(e.crewActions,board,gui,layout)<=top(e.status,board,gui,layout),"status reserved")
   check(bottom(e.createActions,board,gui,layout)<=top(e.status,board,gui,layout),"create status reserved")
   check(e.crewRoster and not e.crewRoster.ScrollingEnabled and #e.crewSlots==6,"six actual rows in one scroll, no nested touch drag")
  end
 end
end
do
 local me,e,gui,board,calls=fixture(true);layoutOf(me,true,844,390)
 me:_handleLobbyList(lobbyList)
 local first=e.lobbyById.a.Api.button;local aRow=e.lobbyById.a.Row
 GUI.SelectedObject=first;e.lobbiesScroll.CanvasPosition=V2.new(0,57)
 for _=1,12 do me:_handleLobbyList({table.clone(lobbyList[1]),table.clone(lobbyList[2])});check(e.lobbyById.a.Api.button==first and e.lobbyById.a.Row==aRow and GUI.SelectedObject==first and e.lobbiesScroll.CanvasPosition.Y==57,"unchanged repeated refresh preserves exact row/button/focus/scroll")end
 local b=table.clone(lobbyList[2]);b.Joinable=true;b.JoinReason=nil;b.ReservedCount=0;b.MemberCount=4;b.OccupiedCount=4
 me:_handleLobbyList({b,lobbyList[1]});check(e.lobbyById.a.Api.button==first and e.lobbyById.a.Row.LayoutOrder==2 and GUI.SelectedObject==first,"reorder keeps actual selected identity")
 local closed=table.clone(lobbyList[1]);closed.Joinable=false;closed.JoinReason="Launching"
 me:_handleLobbyList({closed,b});check(first.Dead and e.lobbyById.a.Api==nil and e.lobbyById.a.Unavailable.Text=="STARTING" and GUI.SelectedObject==e.lobbyById.b.Api.button,"closed row disables and transfers only lost selection")
 me:_handleLobbyList({lobbyList[1],b});first.Activated:Fire();check(#calls==0,"old press cannot join a newly reopened row")
 e.lobbyById.a.Api.button.Activated:Fire();check(#calls==1 and calls[1][1]=="JoinLobby"and calls[1][2]=="a","new actual open row routes exact ID once")
 me._voyageBusy=nil;me._voyagePage="crew";me._invitePanelOpen=true;me._voyageIsHost=true;me._voyageLobbyState={CanInvite=true}
 me:_renderInviteList(inviteList);local a=e.inviteByUser[9].Api.button
 GUI.SelectedObject=a;e.inviteScroll.CanvasPosition=V2.new(0,41)
 me:_renderInviteList({inviteList[2],{UserId=9,DisplayName="New display"},{UserId=9,DisplayName="Duplicate"}})
 check(e.inviteByUser[9].Api.button==a and e.inviteByUser[9].Label.Text=="New display"and #e.inviteRows==2 and GUI.SelectedObject==a and e.inviteScroll.CanvasPosition.Y==41,"invite stable exact UserId/no duplicate")
 me:_renderInviteList({inviteList[2]});check(a.Dead and GUI.SelectedObject==e.inviteByUser[10].Api.button,"retired invite focus")
 a.Activated:Fire();check(#calls==1,"old invite cannot contact different player")
 e.inviteByUser[10].Api.button.Activated:Fire();check(#calls==2 and calls[2][1]=="InvitePlayer"and calls[2][2]==10,"actual invitation route exact user")
 local oldCrew={State="Open",HostUserId=7,Capacity=6,Members={{UserId=7,DisplayName="Captain"},{UserId=9,DisplayName="Guest A"},{UserId=10,DisplayName="Guest B"}},CanInvite=true}
 me._voyageLobbyState=oldCrew;me:_renderLobbyState(oldCrew)
 local kick=e.crewSlots[2].kick.button
 local finger={UserInputType=E.UserInputType.Touch};kick.InputBegan:Fire(finger)
 local revised=table.clone(oldCrew);revised.Members={{UserId=7,DisplayName="Captain"},{UserId=10,DisplayName="Guest B"}}
 me._voyageLobbyState=revised;me:_renderLobbyState(revised);kick.Activated:Fire(finger)
 check(#calls==2,"old kick pointer cannot target different member after roster reorder")
 local deliberate={UserInputType=E.UserInputType.Touch};kick.InputBegan:Fire(deliberate);kick.Activated:Fire(deliberate)
 check(#calls==3 and calls[3][1]=="KickPlayer"and calls[3][2]==10,"fresh kick uses exact current real member")
end
do
 local me,e=fixture(true);me._panel="settings";me.Settings.MusicVolume=0;me.Settings.SfxVolume=0
 me.elements.settings={scroll=instance("ScrollingFrame")};me.elements.settingsPanel=instance("Frame");me.elements.creditsPanel=instance("Frame");me.elements.options=instance("Frame")
 local music=sourceApi.Slider(me,me.elements.settings.scroll,"MusicVolume","Music",1)
 local sfx=sourceApi.Slider(me,me.elements.settings.scroll,"SfxVolume","Effects",2)
 sourceApi.Connect(me)
 music.travel.AbsolutePosition=V2.new(100,0);music.travel.AbsoluteSize=V2.new(200,20)
 local a={UserInputType=E.UserInputType.Touch,Position=V2.new(140,0)}
 local b={UserInputType=E.UserInputType.Touch,Position=V2.new(290,0)}
 music.track.InputBegan:Fire(a);check(me._dragInput==a and math.abs(music.value-.2)<.001,"exact initiating finger")
 sfx.track.InputBegan:Fire(b);UIS.InputChanged:Fire(b);UIS.InputEnded:Fire(b);sfx.track.Activated:Fire(b)
 check(me._dragInput==a and math.abs(music.value-.2)<.001 and sfx.value==0,"second pointer cannot move/release/nudge active slider")
 a.Position=V2.new(220,0);UIS.InputChanged:Fire(a);check(math.abs(music.value-.6)<.001,"original finger real value")
 UIS.InputEnded:Fire(a);music.track.Activated:Fire(a);check(me._dragInput==nil and math.abs(music.value-.6)<.001,"no extra pointer Activated")
 music.track.InputBegan:Fire(a);UIS.WindowFocusReleased:Fire();check(me._dragInput==nil,"focus loss retires drag")
 music.track.InputBegan:Fire(a);me:setInputLocked(true);check(me._dragInput==nil,"lock retires drag");me:setInputLocked(false)
 music.track.InputBegan:Fire(a);me:_closePanel(true);check(me._dragInput==nil and me._panel==nil,"panel close retires drag")
end
print("V1.2 title touch, stable lobby/invite, and pointer ownership",n,"checks")
