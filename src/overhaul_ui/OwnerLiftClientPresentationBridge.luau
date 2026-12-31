--!nonstrict
-- Standalone local UI/streaming seam. No shared HUD edits, RemoteEvent
-- registration, render loop, fake progress, native bootstrap or activation.
-- Future authenticated server transport calls HandleTrustedMessage ONLY.
local M={NativeActivationAllowed=false};local Bridge={};Bridge.__index=Bridge
function M.new(o)
 if type(o)~="table"or type(o.Policy)~="table"or o.Policy.NativeReleaseAllowed~=false or type(o.Policy.newClient)~="function"or type(o.Runtime)~="table"or o.Runtime.NativeReleaseAllowed~=false or type(o.Runtime.NewClientIO)~="function"or type(o.View)~="table"or type(o.View.SetLiftLoadingVisible)~="function"or type(o.View.RetireLiftLoading)~="function"or type(o.Engine)~="table"then return nil,"unverified-local-source-seam"end
 local engine=o.Engine;local markers=o.MarkerReader;local sound=o.SoundPresentation
 if markers~=nil and (type(markers)~="table"or markers.NativeActivationAllowed~=false or type(markers.LeaseMatches)~="function"or type(markers.ObserveCriticalMarker)~="function"or type(markers.Retire)~="function")then return nil,"invalid-exact-marker-reader"end
 if sound~=nil and (type(sound)~="table"or type(sound.HandleLiftArrival)~="function")then return nil,"invalid-verified-arrival-receiver"end
 local lease=if markers then markers.LeaseMatches else engine.LeaseMatches;local observe=if markers then markers.ObserveCriticalMarker else engine.ObserveCriticalMarker
 if type(engine.Schedule)~="function"or engine.ContentProvider==nil or engine.AssetFetchSuccess==nil or type(lease)~="function"or type(observe)~="function"or type(engine.SendReadiness)~="function"then return nil,"missing-stream-readiness-seam"end
 local function retire(token)
  if markers then pcall(markers.Retire)end
  return o.View.RetireLiftLoading(token)
 end
 local deps={Schedule=engine.Schedule,ContentProvider=engine.ContentProvider,AssetFetchSuccess=engine.AssetFetchSuccess,LeaseMatches=lease,ObserveCriticalMarker=observe,SendReadiness=engine.SendReadiness,SetLiftLoadingVisible=o.View.SetLiftLoadingVisible,RetireLiftLoading=retire}
 local ok,io=pcall(o.Runtime.NewClientIO,deps);if not ok then return nil,"client-io-unavailable"end
 local made,client=pcall(o.Policy.newClient,io)
 if not made or type(client)~="table"then return nil,"streaming-client-unavailable"end
 local checked,valid=pcall(function()return type(client.StartWarm)=="function"and type(client.ShowLoading)=="function"and type(client.Cancel)=="function"and type(client.Tick)=="function"end)
 if not checked or not valid then return nil,"streaming-client-unavailable"end
 return setmetatable({Client=client,View=o.View,OwnView=o.OwnView==true,MarkerReader=markers,SoundPresentation=sound,OwnSound=o.OwnSoundPresentation==true,Destroyed=false},Bridge)
end
function Bridge:HandleTrustedMessage(event,...)
 if self.Destroyed then return false end
 local n=select('#',...)
 if event=="Warm"and n==4 then return self.Client:StartWarm(...)
 elseif event=="Overlay"and n==3 then return self.Client:ShowLoading(...)
 elseif event=="CancelWarm"and n==2 then return self.Client:Cancel(...)
 elseif event=="Lift.Arrival"and n==1 then
  -- Only the authenticated transport's one receipt, never input/ETA/overlay.
  -- The separate verified sound receiver owns actual actor/session/source
  -- proof and deduplication; pass the actual accepted Client.Active record.
  local r=...;local a=self.Client.Active;local sound=self.SoundPresentation
  if not sound or not a or a.Reported~=true or type(r)~="table"or r.Token~=a.Token or r.LeaseKey~=a.LeaseKey or r.DestinationFloorId~=a.Floor or r.Phase~="OpenDestination"or r.ReturnOrLobby~=false or r.ActualDestinationDoorOpenVerified~=true or r.ActualDestinationDockVerified~=true then return false end
  local fields={ActorId=true,Token=true,LeaseKey=true,OriginFloorId=true,DestinationFloorId=true,Phase=true,ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=true};local count=0;for k in pairs(r)do if not fields[k]then return false end;count+=1 end;if count~=9 then return false end
  local ok,accepted=pcall(sound.HandleLiftArrival,sound,r,a);return ok and accepted==true
 end
 return false
end
function Bridge:Step(now)if not self.Destroyed then self.Client:Tick(now)end end
function Bridge:Destroy()
 if self.Destroyed then return end
 local a=self.Client.Active;if a then self.Client:Cancel(a.Token,a.LeaseKey)end
 self.Destroyed=true
 if self.MarkerReader then pcall(self.MarkerReader.Retire)end
 if self.OwnSound and self.SoundPresentation and type(self.SoundPresentation.Destroy)=="function"then pcall(self.SoundPresentation.Destroy,self.SoundPresentation)end
 if self.OwnView and type(self.View.Destroy)=="function"then self.View:Destroy()end
end
function M.BindNative()return nil,"trusted-native-lift-and-ui-transport-commissioning-required"end
return table.freeze(M)
