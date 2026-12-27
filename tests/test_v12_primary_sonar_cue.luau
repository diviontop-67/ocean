--!nonstrict
-- Execute the real central client's exact accepted-scan audio block in
-- isolation. Capture renderer remains sole visual owner; no audio engine.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox")
local source=fs.readFile("src/submarine/SubmarineClient.client.luau")
local i=assert(source:find("if view.SessionId~=lastSonarSession then",1,true))
local j=assert(source:find("\n\t\tlocal target=view.Target",i,true))
local body=source:sub(i,j-1)
local fn=luau.load("local lastSonarSession,lastSonarAt=nil,nil\nreturn function(view,state)\n"..body.."\nend",{
 environment={Workspace={GetServerTimeNow=function()return 1.8e9+10 end},audio={PlayCue=function()end}}
})()
local n=0;local function check(v,m)n+=1;assert(v,m or ("check"..n))end
local now=1.8e9+10;local played={}
local runner=luau.load("local lastSonarSession,lastSonarAt=nil,nil\nreturn function(view,state)\n"..body.."\nend",{
 environment={Workspace={GetServerTimeNow=function()return now end},audio={PlayCue=function(_,key,origin,id,gain)played[#played+1]={Key=key,Origin=origin,Id=id,Gain=gain}end}}
})()
local v=rb.Vector3.new
local state={ExpeditionId="world:trip",Phase="Capture",Position=v(90,-10,50),SonarRange=150}
local view={SensorAvailable=true,SessionId=state.ExpeditionId,ExpeditionId=state.ExpeditionId,ServerTime=now,SonarAt=now-.2,SonarOrigin=v(75,-10,40),SonarRange=84,SonarReadyAt=now+4.8}
runner(view,state);runner(view,state)
check(#played==1 and played[1].Key=="Sonar.Ping"and played[1].Origin==view.SonarOrigin and played[1].Origin~=state.Position,"exact canonical origin, single ping")
check(played[1].Id:find("SonarPrimary:world:trip:",1,true)~=nil)
view.SonarReadyAt=now+5;runner(view,state);check(#played==1,"inferred cooldown cannot duplicate")
view.SonarAt=now-5;runner(view,state);check(#played==1,"stale scan")
view.SonarAt=now+.5;runner(view,state);check(#played==1,"future scan")
now+=5;view.SonarAt=now-.1;view.ServerTime=now;view.SonarRange=500;runner(view,state);check(#played==1,"unbounded radius")
view.SonarRange=70;view.SonarOrigin=v(0/0,0,0);runner(view,state);check(#played==1,"nonfinite origin")
view.SonarOrigin=v(70,-11,48);view.ExpeditionId="other";runner(view,state);check(#played==1,"wrong expedition")
view.ExpeditionId=state.ExpeditionId;view.ServerTime=now-2;runner(view,state);check(#played==1,"stale view")
view.ServerTime=now;runner(view,state);check(#played==2 and played[2].Origin==view.SonarOrigin,"fresh accepted second scan")
now+=5;view.SonarAt=now-.1;view.ServerTime=now;view.SensorAvailable=false;runner(view,state)
check(#played==2,"unavailable sensor cannot fabricate a new ping")
view.SensorAvailable=true;runner(view,state);check(#played==3,"same genuine fresh accepted scan plays only when exact sensor proof arrives")

-- verify actual enclosing route already requires active matching session + UI
-- acceptance, no old ambience emitter or timer. No fabricated VFX.
check(source:find('view.SessionId~=state.ExpeditionId then return end',1,true)~=nil)
check(source:find('if not ui or not ui:applyCapture(view)then return end',1,true)~=nil)
check(not source:find("ambience.SonarPulse",1,true))
local amb=fs.readFile("src/overhaul_world/WorldAmbience.luau")
check(not amb:find("AcceptedSonarWave_",1,true) and not amb:find("function A:SonarPulse",1,true))
print("Actual primary sonar cue: "..n.." checks, one canonical owner, no inferred cooldown or duplicate ring")
