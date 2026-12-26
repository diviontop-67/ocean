--!nonstrict
-- Original single gameplay music loop, independent of SFX,
-- ambience, vehicle phase and weather. Never creates or guesses a SoundId.
local Music={};Music.__index=Music
local TEMPLATE="Music_ExplorationLoop"
local BASE_GAIN=.36
local RETRY=4
local FAILED_RETRY=18
local LOAD_GRACE=18
local active=nil

local function finite(n)return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
local function safe(fn,fallback)local ok,x=pcall(fn);if ok then return x end;return fallback end
local function defaultRegistry()
 local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12")
 local t=v and v:FindFirstChild("Templates");return t and t:FindFirstChild("Audio")
end
local function defaultVolume()
 local p=game:GetService("Players").LocalPlayer
 return p and p:GetAttribute("TT_MusicVolume")
end
local function defaultAuthorized()
 local p=game:GetService("Players").LocalPlayer
 return p~=nil and workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12" and workspace:GetAttribute("TT_SubmarineRuntimeReady")==true
  and p:GetAttribute("TT_V12OwnerKey")~=nil and p:GetAttribute("VoyageMode")=="Game"
end
local function defaultMenuInactive()
 return workspace:GetAttribute("StormMenuActive")~=true and workspace:GetAttribute("MenuAudioActive")~=true
end
local function verified(reg)
 if not reg then return nil end
 local result=nil
 -- Reject ambiguous registry names; never pick arbitrary first match.
 for _,s in ipairs(reg:GetChildren())do
  if s.Name==TEMPLATE then
   if result or not s:IsA("Sound")or s:GetAttribute("TT_VerifiedCue")~=true or not s.Archivable
    or type(s.SoundId)~="string" or not s.SoundId:match("^rbxassetid://[1-9]%d*$")then return nil end
   result=s
  end
 end
 return result
end
function Music.new(opts)
 opts=opts or {};return setmetatable({
  Reg=opts.registry or defaultRegistry,Volume=opts.volume or defaultVolume,
  Authorized=opts.authorized or defaultAuthorized,MenuInactive=opts.menuInactive or defaultMenuInactive,
  Now=opts.now or os.clock,Root=opts.root or function()return game:GetService("SoundService")end,
  MakeSound=opts.makeSound or function()return Instance.new("Sound")end,
  Heartbeat=opts.heartbeat or function(fn)return game:GetService("RunService").Heartbeat:Connect(fn)end,
  Play=opts.playSound or function(s)s:Play()end,Pause=opts.pauseSound or function(s)s:Pause()end,
  Resume=opts.resumeSound or function(s)s:Resume()end,StopSound=opts.stopSound or function(s)s:Stop()end,
  IsLoaded=opts.isLoaded or function(s)return s.IsLoaded end,
  IsPlaying=opts.isPlaying or function(s)return s.IsPlaying end,
  NextProbe=0,Sound=nil,SoundId=nil,Paused=false,Gain=0,PlayAt=0,Running=false,
 },Music)
end
function Music:_retire()
 local s=self.Sound
 if s then pcall(self.StopSound,s);pcall(function()s:Destroy()end)end
 self.Sound=nil;self.SoundId=nil;self.Paused=false;self.Gain=0;self.PlayAt=0
end
function Music:_load(now,source,root)
 self.NextProbe=now+RETRY
 local copy=nil
 local ok=pcall(function()
  copy=self.MakeSound();assert(copy~=nil and copy:IsA("Sound"))
  -- Read only the exact verified asset reference; fresh Sound deliberately
  -- inherits no groups, effects or playback state from the import template.
  copy.Name="ClientV12ExplorationMusic";copy.SoundId=source.SoundId
  copy.Volume=0;copy.PlaybackSpeed=1;copy.Looped=true
  self.StopSound(copy);copy.TimePosition=0;copy.Parent=root
  self.Play(copy)
 end)
 if not ok then
  if copy then pcall(function()copy:Destroy()end)end
  self.NextProbe=now+FAILED_RETRY;return false
 end
 self.Sound=copy;self.SoundId=source.SoundId;self.Paused=false;self.Gain=0;self.PlayAt=now
 return true
end
function Music:Update(dt)
 if not self.Running then return end
 local now=safe(self.Now,nil)
 if not finite(now)then self:_retire();return end
 local allowed=safe(self.Authorized,false)==true
 if not allowed then self:_retire();self.NextProbe=now;return end
 local menu=safe(self.MenuInactive,false)==true
 local s=self.Sound
 if s and (not s.Parent or s.Parent~=safe(self.Root,nil))then self:_retire();s=nil;self.NextProbe=now end
 if not menu then
  self.NextProbe=now
  if s then
   s.Volume=0;self.Gain=0
   if not self.Paused then
    local ok=pcall(self.Pause,s)
    if ok then self.Paused=true else self:_retire()end
   end
  end
  -- No clone, Play, Resume, or retry while menu audio owns the handoff.
  return
 end
 if now>=self.NextProbe then
  self.NextProbe=now+RETRY
  local source=safe(function()return verified(self.Reg())end,nil)
  -- Revoke/reload an actually changed registry, not volume or gameplay phase.
  if s and (not source or source.SoundId~=self.SoundId)then self:_retire();s=nil end
  if not s and source then
   local root=safe(self.Root,nil)
   if root then self:_load(now,source,root);s=self.Sound end
  end
 end
 if not s then return end
 if self.Paused then
  -- Resume retains TimePosition; never Play a paused loaded loop again.
  local ok=pcall(self.Resume,s)
  if not ok then self:_retire();self.NextProbe=now+FAILED_RETRY;return end
  self.Paused=false;self.PlayAt=now
 end
 if now-self.PlayAt>=LOAD_GRACE then
  if safe(function()return self.IsLoaded(s)end,false)~=true or safe(function()return self.IsPlaying(s)end,false)~=true then
   self:_retire();self.NextProbe=now+FAILED_RETRY;return
  end
 end
 local volume=safe(self.Volume,nil)
 -- Nil means profile has not been accepted or slider callback unavailable.
 -- Never cause an unexpected audible default before a saved mute arrives.
 local target=if finite(volume)then math.clamp(volume,0,1)*BASE_GAIN else 0
 if target<=.0001 then self.Gain=0
 else
  local delta=if finite(dt)then math.clamp(dt,0,.25) else 0
  self.Gain+=(target-self.Gain)*(1-math.exp(-delta*2.1))
 end
 s.Volume=math.clamp(self.Gain,0,BASE_GAIN)
end
function Music:Start()
 if self.Running then return end
 if active and active~=self then active:Stop()end;active=self
 self.Running=true;self.NextProbe=0
 self.Connection=self.Heartbeat(function(dt)self:Update(dt)end)
 self:Update(0)
end
function Music:Stop()
 if self.Connection then self.Connection:Disconnect();self.Connection=nil end
 self.Running=false;self:_retire();self.NextProbe=0
 if active==self then active=nil end
end
return Music
