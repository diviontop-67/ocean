-- Actual native-shaped GUI component/approved icon source. Only platform-only
-- TextButton signals are represented by its real caller contract at this layer;
-- the full Controller fixture separately runs the native-equivalent input path.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local n=0
local function check(x,m)n+=1;assert(x,m or ("check "..n))end
local function eq(a,b,m)check(a==b,(m or "value")..": "..tostring(a).." expected "..tostring(b))end
local env={Instance=r.Instance,Color3=r.Color3,ColorSequence=r.ColorSequence,UDim=r.UDim,UDim2=r.UDim2,Vector2=r.Vector2,Enum=r.Enum,game={GetService=function()return {SelectedObject=nil,PreferredTransparency=1}end}}
local context=table.clone(env)
local A=luau.load(fs.readFile("src/overhaul_ui/OverhaulUIIconArt.luau"),{environment=context})()
local te=table.clone(env);te.script={Parent={OverhaulUIIconArt="Art"}};te.require=function()return A end
local T=luau.load(fs.readFile("src/overhaul_ui/OverhaulUITheme.luau"),{environment=te})()
local HA=luau.load(fs.readFile("src/overhaul_ui/OverhaulUIHudIconArt.luau"),{environment=env})()
local he=table.clone(env);he.script={Parent={OverhaulUIIconArt="Art",OverhaulUIHudIconArt="HudArt"}};he.require=function(k)return if k=="Art"then A else HA end
local H=luau.load(fs.readFile("src/overhaul_ui/OverhaulUIHudComponents.luau"),{environment=he})()
local root=r.Instance.new("Frame");root.Size=r.UDim2.fromOffset(844,390)
local h=H.CreateStatus(root,T)
for _,node in ipairs({h.Status,h.Pods,h.Hull.Row,h.Shield.Row,h.Cargo.Row})do
 eq(node.BackgroundTransparency,1,"unboxed status");eq(node:FindFirstChildOfClass("UIStroke"),nil,"no enclosing stroke");eq(node:FindFirstChildOfClass("UIGradient"),nil,"no enclosing gradient")
 eq(node.Active,false);eq(node.Interactable,false)
end
eq(h.Hull.Icon:GetAttribute("TT_IconArtKey"),"Health")
eq(h.Shield.Icon:GetAttribute("TT_IconArtKey"),"Shield")
eq(h.Cargo.Icon:GetAttribute("TT_IconArtKey"),"Cargo")
eq(h.Hull.Icon:GetAttribute("TT_StyleBSprite"),"Health");eq(h.Shield.Icon:GetAttribute("TT_StyleBSprite"),"Shield");eq(h.Cargo.Icon:GetAttribute("TT_StyleBSprite"),"Cargo")
for _,row in ipairs({h.Hull,h.Shield,h.Cargo})do
 eq(row.Icon:GetAttribute("TT_HudSoftOriginal"),row.Icon:GetAttribute("TT_IconArtKey"));check(math.abs(row.Label.TextStrokeTransparency-.24)<1e-5);check(math.abs(row.Number.TextStrokeTransparency-.24)<1e-5)
 for _,node in ipairs(row.Icon:GetChildren())do
  check(node:GetAttribute("TT_IconInk")~=true)
  local stroke=node:FindFirstChildOfClass("UIStroke");if stroke then check(stroke.Thickness<=.91 and math.max(stroke.Color.R,stroke.Color.G,stroke.Color.B)>.26)end
 end
end
local function bounds(o,container)
 local p,s=o.Position,o.Size
 check(p.X.Scale==0 and p.Y.Scale==0 and s.X.Scale==0 and s.Y.Scale==0,"native physical geometry")
 check(p.X.Offset>=0 and p.Y.Offset>=0 and p.X.Offset+s.X.Offset<=container.Size.X.Offset and p.Y.Offset+s.Y.Offset<=container.Size.Y.Offset,"child fits allocated coordinates "..o.Name)
end
local function snapshot(data,status,pods)
 h:layout(status,pods,0);h:set(data)
 for _,row in ipairs({h.Hull,h.Shield,h.Cargo})do
  bounds(row.Row,if row==h.Cargo then h.Pods else h.Status)
  for _,o in ipairs({row.Icon,row.Label,row.Number,row.Object})do bounds(o,row.Row)end
  if row.Giant and row.Giant.Visible then bounds(row.Giant,row.Row)end
  check(row.Label.Position.Y.Offset+row.Label.Size.Y.Offset<=row.Object.Position.Y.Offset,"text above individual fill track")
  check(row.Number.Position.Y.Offset+row.Number.Size.Y.Offset<=row.Object.Position.Y.Offset,"number above track")
 end
end
local status={X=10,Y=80,W=188,H=62}
local pods={X=10,Y=146,W=188,H=32}
local d={Health=92,HealthMax=100,Shield=34,ShieldMax=50,PodCount=1,PodCapacity=3,MassKg=2.4,MassCapacityKg=8}
snapshot(d,status,pods)
eq(h.HullLabel.Text,"Health");eq(h.HullNumber.Text,"92%");eq(h.ShieldLabel.Text,"Shield");eq(h.ShieldNumber.Text,"34/50");eq(h.CargoLabel.Text,"Cargo");eq(h.PodText.Text,"1/3 · 2.4/8kg")
check(math.abs(h.Hull.Fill.Size.X.Scale-.92)<1e-6);check(math.abs(h.Shield.Fill.Size.X.Scale-.68)<1e-6)
check(math.abs(h.Cargo.Fill.Size.X.Scale-1/3)<1e-6,"limiting actual slot or mass ratio")
local children=#root:GetDescendants();local layout=h.LayoutKey
for _=1,50 do h:set(d);h:layout(status,pods,0)end
eq(#root:GetDescendants(),children);eq(h.LayoutKey,layout)
d.PodCount=1;d.MassKg=7.5;h:set(d);check(math.abs(h.Cargo.Fill.Size.X.Scale-.9375)<1e-6)
d.Health=12;d.DamageActive=true;d.DamageKind="Hull";h:set(d);eq(h.Hull.Tone,T.Colors.Coral);eq(h.Hull.Number.TextColor3,T.Colors.Coral);eq(h.Hull.Label.Text,"Health")
d.DamageKind="Shield";d.CargoOverLimit=true;h:set(d);eq(h.Shield.Number.TextColor3,T.Colors.Cyan);eq(h.Cargo.Tone,T.Colors.Coral);eq(h.Cargo.Number.TextColor3,T.Colors.Coral)
d.LargePodCount=1;d.LargePodCapacity=1;d.LargeMassKg=285.3;d.LargeMassCapacityKg=320
local giantPods={X=10,Y=146,W=188,H=48};snapshot(d,status,giantPods)
eq(h.GiantText.Visible,true);eq(h.GiantText.Text,"Giant 1/1 · 285.3/320kg")
d.CargoOverLimit=false;d.LargePodCount=nil;d.LargePodCapacity=nil;d.PodCount=7;d.PodCapacity=10;d.MassKg=36;d.MassCapacityKg=52.5
local narrow={X=8,Y=79,W=149,H=62};local compact={X=8,Y=145,W=149,H=32};snapshot(d,narrow,compact)
eq(h.GiantText.Visible,false);eq(h.PodText.Text,"7/10 · 36.0/52.5kg")
check(h.PodText.Size.X.Offset>100,"compact cargo value uses full text lane")
h:set({Health=0/0,HealthMax=100,Shield=math.huge,ShieldMax=50});eq(h.Hull.Number.Text,"—");eq(h.Shield.Number.Text,"—");eq(h.PodText.Text,"—")
-- Explicit native visual record following T.button's actual set/setIcon
-- protocol. Production Controller fixture exercises full events independently.
local function record(name,iconKey)
 local b=r.Instance.new("TextButton");b.Name=name;b.Size=r.UDim2.fromOffset(44,44);b.Parent=root
 local round=T.round(b,13);local edge=T.edge(b,T.Colors.Outline,3);local grad=T.gradient(b,T.Colors.White,T.Colors.Deep)
 local inset=T.make("Frame",b,{Name="ButtonInset"});T.round(inset,10);T.edge(inset,T.Colors.Cyan,1.5)
 T.make("Frame",b,{Name="Inlay"})
 local txt=T.label(b,"ATTACK",12,{Bold=true});local icon=T.icon(b,iconKey,T.Colors.White)
 local rec={Object=b,Round=round,Edge=edge,Gradient=grad,Text=txt,Icon=icon,IconKey=iconKey,Style="hud",Enabled=true,Callbacks=0}
 function rec:set(label,enabled,kind,force)
  if not force and self.RenderedLabel==label and self.RenderedEnabled==(enabled~=false)and self.RenderedKind==(kind or self.Style)then return end
  self.Callbacks+=1;self.RenderedLabel=label;self.RenderedEnabled=enabled~=false;self.RenderedKind=kind or self.Style
  self.Text.Text=label;self.Enabled=enabled~=false;self.Style=kind or self.Style
  b.Active=self.Enabled;b.Interactable=self.Enabled;b.Selectable=self.Enabled
  A.SetEnabled(self.Icon,self.Enabled)
 end
 function rec:setIcon(k)
  self.Icon:Destroy();self.Icon=T.icon(b,k,T.Colors.White);self.IconKey=k;self:set(self.Text.Text,self.Enabled,self.Style,true)
 end
 return rec
end
local action=record("Attack","BubbleRepeater");local originalIconSize=action.Icon.Size;local originalTextSize=action.Text.Size;action.Icon.AnchorPoint=r.Vector2.new(.5,.5);local originalAnchor=action.Icon.AnchorPoint
for _,d0 in ipairs({72,78,86})do
 local rect={X=0,Y=0,W=d0,H=d0};T.place(action.Object,rect);H.StyleAction(action,T,"Attack",rect)
 action:set("ATTACK",true,"primary")
 bounds(action.Icon,action.Object);bounds(action.Text,action.Object);eq(action.Icon.AnchorPoint,r.Vector2.zero)
 check(action.Icon.Size.X.Offset>=44 and action.Icon.Size.X.Offset<=54,"primary icon target")
 check(action.Text.TextSize>=12 and action.Text.TextSize<=16)
 check(action.Icon.Position.Y.Offset+action.Icon.Size.Y.Offset<=action.Text.Position.Y.Offset+1,"no overlapping action art")
end
eq(action.Icon:GetAttribute("TT_HudIconArtKey"),"BubbleRepeater");check(math.abs(action.Text.TextStrokeTransparency-.15)<1e-5)
local setCount=action.Callbacks;local actionNodes=#action.Object:GetDescendants()
for _=1,50 do H.StyleAction(action,T,"Attack",{W=86,H=86});action:set("ATTACK",true,"primary")end
eq(action.Callbacks,setCount);eq(#action.Object:GetDescendants(),actionNodes)
action:set("COOLDOWN",false,"hud");eq(action.Object.Active,false);eq(action.Object.Interactable,false);eq(action.Icon:GetAttribute("TT_IconEnabled"),false)
action:setIcon("SonicDisruptor");eq(action.Icon:GetAttribute("TT_IconArtKey"),"SonicDisruptor");eq(action.Icon:GetAttribute("TT_HudIconArtKey"),"SonicDisruptor");eq(action.Icon.Size.X.Offset,54)
action:set("ATTACK",true,"primary");eq(action.Object.Active,true);eq(action.Icon:GetAttribute("TT_IconEnabled"),true)
local wrapped=action.set
H.ResetAction(action);eq(action.HudVisual.Active,false);eq(action.Icon.Size,originalIconSize);eq(action.Text.Size,originalTextSize);eq(action.Icon.AnchorPoint,originalAnchor);eq(action.Icon:GetAttribute("TT_HudIconArtKey"),nil);eq(action.Icon:GetAttribute("TT_IconArtKey"),"SonicDisruptor")
H.ResetAction(action);eq(action.set,wrapped)
H.StyleAction(action,T,"Attack",{W=86,H=86});eq(action.HudVisual.Active,true);eq(action.set,wrapped);eq(action.Icon.Size.X.Offset,54);eq(action.Icon:GetAttribute("TT_HudIconArtKey"),"SonicDisruptor")
local cap=record("Capture","Grab")
for _,d0 in ipairs({56,61,67})do local r0={X=0,Y=0,W=d0,H=d0};T.place(cap.Object,r0);H.StyleAction(cap,T,"Capture",r0);cap:set("CAPTURE",true,"primary");bounds(cap.Icon,cap.Object);bounds(cap.Text,cap.Object);check(cap.Icon.Size.X.Offset>=34 and cap.Icon.Size.X.Offset<=42)end
-- Actual modern 640/720/844 challenge layout allocates 184x54.
-- Smaller legacy/context lanes keep the original stacked icon arrangement.
local wideRect={X=0,Y=0,W=184,H=54}
T.place(cap.Object,wideRect);H.StyleAction(cap,T,"Capture",wideRect)
local holdNodes=#cap.Object:GetDescendants()
for _,message in ipairs({"HOLD","RELEASE","HOLD LMB","HOLD R2","WAIT…"})do
 cap:set(message,true,"primary")
 bounds(cap.Icon,cap.Object);bounds(cap.Text,cap.Object)
 check(cap.Icon.Position.X.Offset+cap.Icon.Size.X.Offset<cap.Text.Position.X.Offset,"wide challenge horizontal nonoverlap")
 check(cap.Text.TextSize>=16 and cap.Text.TextSize<=18,"wide real hold/release bold readable type")
 eq(#cap.Object:GetDescendants(),holdNodes)
end
local holdCalls=cap.Callbacks
for _=1,60 do H.StyleAction(cap,T,"Capture",wideRect);cap:set("WAIT…",true,"primary")end
eq(cap.Callbacks,holdCalls,"stable hold label and unchanged layout do no repeated restyle")
local squ={X=0,Y=0,W=60,H=60};T.place(cap.Object,squ);H.StyleAction(cap,T,"Capture",squ);cap:set("CAPTURE",true,"primary")
check(cap.Icon.Size.X.Offset>=34 and cap.Icon.Size.X.Offset<=42)
check(cap.Icon.Position.Y.Offset+cap.Icon.Size.Y.Offset<=cap.Text.Position.Y.Offset+1,"square capture stays stacked")
local tool=record("Weapon1","BubbleRepeater");T.place(tool.Object,{X=0,Y=0,W=44,H=44});H.StyleAction(tool,T,"Tool",{W=44,H=44});tool:set("BUB",true,"hud")
bounds(tool.Icon,tool.Object);bounds(tool.Text,tool.Object)
local unselected=tool.Gradient.Color;tool:set("BUB",true,"primary");check(tool.Gradient.Color~=unselected,"selected actual equipped slot visibly distinct")
-- Desktop action cluster has one identical physical visual envelope for
-- all five genuine roles; semantic colors and actual equipped glyph differ.
local desktop={
 {action,"Attack","ATTACK"},{cap,"Capture","CAPTURE"},{tool,"Tool","BUB"},
 {record("Sonar","Sonar"),"Tool","SCAN"},{record("Secondary","ReLevel"),"Secondary","LEVEL"},
}
for _,d0 in ipairs({66,54,44})do
 local q={X=0,Y=0,W=d0,H=d0};local ref=nil
 for _,d1 in ipairs(desktop)do
  local b=d1[1];T.place(b.Object,q);H.StyleAction(b,T,d1[2],q,true);b:set(d1[3],true,"hud")
  bounds(b.Icon,b.Object);bounds(b.Text,b.Object)
  local layout={b.Object.Size,b.Icon.Size,b.Icon.Position,b.Text.Size,b.Text.Position,b.Round.CornerRadius,b.Edge.Thickness}
  if not ref then ref=layout else for i,v in ipairs(layout)do eq(v,ref[i],"uniform desktop visual geometry")end end
 end
end
-- Same actual control can return to a touch screen (device change) without
-- retaining desktop glyph sizes or recursively attaching style setters.
local result=action.set
H.StyleAction(action,T,"Attack",{W=86,H=86},false);eq(action.set,result);eq(action.Icon.Size.X.Offset,54)
local nav=record("More","More");local originalNavStroke=nav.Text.TextStrokeTransparency
local n0=#nav.Icon:GetDescendants();H.StyleAction(nav,T,"Nav",{W=44,H=44});eq(nav.Icon:GetAttribute("TT_HudSoftOriginal"),"More");check(math.abs(nav.Text.TextStrokeTransparency-.15)<1e-5)
for _,node in ipairs(nav.Icon:GetChildren())do local stroke=node:FindFirstChildOfClass("UIStroke");if stroke then check(stroke.Thickness<=.91 and math.max(stroke.Color.R,stroke.Color.G,stroke.Color.B)>.26)end end
H.ResetAction(nav);eq(nav.Icon:GetAttribute("TT_HudSoftOriginal"),nil);eq(nav.Text.TextStrokeTransparency,originalNavStroke);eq(#nav.Icon:GetDescendants(),n0)
local restored=0;for _,node in ipairs(nav.Icon:GetChildren())do local stroke=node:FindFirstChildOfClass("UIStroke");if stroke and stroke.Thickness>1.2 then restored+=1 end end;check(restored>0,"original non-flight glyph restored")
local count=0;for _ in pairs(A.Keys)do count+=1 end;eq(count,40,"all approved art retained, no new icon")
-- Missing accepted per-slot identity retains the generic fist fallback.
-- Known fixed equipment uses the actual existing approved per-item glyph.
for _,name in ipairs({"Weapon1","Weapon2"})do
 local attackSlot=record(name,name);H.StyleAction(attackSlot,T,"Attack",{W=86,H=86})
 eq(attackSlot.Icon:GetAttribute("TT_HudIconArtKey"),"AttackFist");eq(attackSlot.Icon:GetAttribute("TT_IconArtKey"),name);eq(attackSlot.Icon:GetAttribute("TT_StyleBSprite"),"AttackFist")
 attackSlot:set("ATTACK "..name:sub(-1),true,"hud");check(math.abs(attackSlot.Text.TextStrokeTransparency-.15)<1e-5)
 H.ResetAction(attackSlot);eq(attackSlot.Icon:GetAttribute("TT_HudIconArtKey"),nil);eq(attackSlot.Icon:GetAttribute("TT_IconArtKey"),name);eq(attackSlot.Icon:GetAttribute("TT_StyleBSprite"),nil);eq(attackSlot.HudVisual.LabelPlate.Visible,false)
end
for _,name in ipairs({"BubbleRepeater","SonicDisruptor","TetherHarpoon","ArcLance"})do
 for _,slot in ipairs({"Weapon1","Weapon2"})do
  local direct=record(slot,name);H.StyleAction(direct,T,"Attack",{W=86,H=86});eq(direct.Icon:GetAttribute("TT_HudIconArtKey"),name);eq(direct.Icon:GetAttribute("TT_IconArtKey"),name);eq(direct.Icon:GetAttribute("TT_StyleBSprite"),name)
  direct:set("FIXED",false,"hud");check(direct.Icon:GetAttribute("TT_StyleBSpriteDisabled")==true);H.ResetAction(direct);eq(direct.Icon:GetAttribute("TT_HudIconArtKey"),nil);eq(direct.Icon:GetAttribute("TT_IconArtKey"),name)
 end
end
local net=record("Primary","Grab");H.StyleAction(net,T,"Capture",{W=72,H=72},true);eq(net.Icon:GetAttribute("TT_StyleBSprite"),"Net");eq(net.Icon:GetAttribute("TT_IconArtKey"),"Grab");net:setIcon("Home");eq(net.Icon:GetAttribute("TT_StyleBSprite"),"Dock");eq(net.Icon:GetAttribute("TT_HudIconArtKey"),"Dock");eq(net.Icon:GetAttribute("TT_IconArtKey"),"Home")
local scan=record("Sonar","Sonar");H.StyleAction(scan,T,"Secondary",{W=44,H=44});eq(scan.Icon:GetAttribute("TT_HudIconArtKey"),nil);eq(scan.Icon:GetAttribute("TT_HudSoftOriginal"),"Sonar")
-- Single slim true chase track with generic Fish and one accepted % only.
local skill=H.CreateChallenge(root,T)
for _,sz in ipairs({{220,52},{330,58},{420,62},{240,48}})do
 local rr={X=8,Y=40,W=sz[1],H=sz[2]};skill:layout(rr,0)
 skill.ChallengeBand.Position=r.UDim2.fromScale(.35,0);skill.ChallengeBand.Size=r.UDim2.fromScale(.25,1);skill.ChallengeMarker.Position=r.UDim2.fromScale(.47,.5)
 skill.ChallengeProgress:set(.489)
 for _,o in ipairs({skill.ChallengeTrack,skill.ChallengeProgressLabel})do bounds(o,skill.Object)end
 eq(skill.Object.BackgroundTransparency,1);eq(skill.Object:FindFirstChildOfClass("UIStroke"),nil)
 check(skill.ChallengeTrack.Position.Y.Offset+skill.ChallengeTrack.Size.Y.Offset<skill.ChallengeProgressLabel.Position.Y.Offset)
 eq(skill.ChallengeProgressLabel.Text,"48%");check(math.abs(skill.ChallengeProgressLabel.TextStrokeTransparency-.24)<1e-5);eq(skill.ChallengeProgress.Ratio,.489)
 eq(skill.ChallengeTime,nil);eq(skill.ChallengeHint,nil);eq(skill.ChallengeDirection,nil)
 local labelCount=0;for _,o in ipairs(skill.Object:GetDescendants())do if o:IsA("TextLabel")then labelCount+=1 end end;eq(labelCount,1)
 check(skill.ChallengeMarker.Size.X.Offset<=2*skill.ChallengeTrack.Position.X.Offset,"target remains within card when touching either end")
 eq(skill.ChallengeMarker:FindFirstChild("Icon_Fish"):GetAttribute("TT_HudSoftOriginal"),"Fish")
end
skill.ChallengeProgress:set(.999);eq(skill.ChallengeProgressLabel.Text,"99%")
skill.ChallengeProgress:set(1);eq(skill.ChallengeProgressLabel.Text,"100%")
skill.ChallengeProgress:set(0/0);eq(skill.ChallengeProgressLabel.Text,"—")
skill.ChallengeProgress:set(.48);eq(skill.ChallengeProgressLabel.Text,"48%")
local cardNodes=#skill.Object:GetDescendants();for _=1,60 do skill:layout({X=8,Y=40,W=240,H=52},0);skill.ChallengeProgress:set(.48)end;eq(#skill.Object:GetDescendants(),cardNodes)
-- Actual two moving thumb records. New layer attaches to the moving knob,
-- no extra actionable nodes or repositioning; preserve the genuine axis object.
for _,right in ipairs({false,true})do
 local b=r.Instance.new("Frame");b.Name=if right then "RightStick"else "LeftStick";b.Active=true;b.Parent=root
 local k=r.Instance.new("Frame");k.Name="Thumb";k.AnchorPoint=r.Vector2.new(.5,.5);k.Position=r.UDim2.fromScale(.7,.3);k.Size=r.UDim2.fromScale(.48,.48);k.ZIndex=6;k.Parent=b
 local old=T.icon(b,if right then "Sonar"else "Sub",T.Colors.White)
 local j:any={Object=b,Knob=k,Axes=if right then {"Yaw","Pitch"}else {"Strafe","Surge"}}
 local p0,s0=k.Position,k.Size;local axes=j.Axes
 H.StyleJoystick(j,T,right);eq(j.HudGlyph.Parent,k);eq(j.HudGlyph:GetAttribute("TT_HudIconArtKey"),if right then "LookStick"else "MoveStick")
 eq(old.Visible,false);eq(k.Position,p0);eq(k.Size,s0);eq(j.Axes,axes);eq(b.Active,true);eq(k.Active,false)
 local nodes=#b:GetDescendants();H.StyleJoystick(j,T,right);eq(#b:GetDescendants(),nodes)
end
-- Optional private raster attachment consumes only source-selected art.
-- The normal path is the same native art/input. On exit the optional image
-- releases and the ordinary category art is restored.
local drawn,released=0,0
local provider={Enabled=true,Draw=function(_,parent,key,on)drawn+=1;check(parent:GetAttribute("TT_StyleBSprite")==key);check(on==true or on==false)end,Release=function(_,parent)released+=1 end}
check(H.BindPrivateRasterProvider(root,provider))
local probe=record("Primary","Grab");H.StyleAction(probe,T,"Capture",{W=72,H=72},true)
check(drawn==1 and probe.Icon:GetAttribute("TT_StyleBSprite")=="Net"and #probe.Icon:GetDescendants()>2)
H.ResetAction(probe);check(released==1 and probe.Icon:GetAttribute("TT_StyleBSprite")==nil and probe.Icon:GetAttribute("TT_IconArtKey")=="Grab")
H.UnbindPrivateRasterProvider(root)
root:Destroy();print("Actual transparent status and chunky HUD action components: "..n.." checks passed")
