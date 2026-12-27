--!nonstrict
-- Independent, honest return transfer UI. It can run over a rejected Game
-- arrival or title/lobby loader; it never recreates a fake menu membership.
local R={}
local validReason={left=true,kicked=true,closed=true,rejected=true}
function R.Read(player)
 local state=player:GetAttribute("VoyageReturnStatus")
 if state~="Returning"and state~="Retry"then return nil end
 local why=player:GetAttribute("VoyageReturnReason")
 local attempt=player:GetAttribute("VoyageReturnAttempt")
 if not validReason[why]or type(attempt)~="number"or attempt~=attempt or attempt<0 or attempt%1~=0 then return nil end
 local msg=player:GetAttribute("VoyageReturnMessage")
 return {State=state,Reason=why,Attempt=attempt,Message=if type(msg)=="string"and #msg>0 then msg:sub(1,180)else (if state=="Retry"then "We could not return you to the harbor yet."else "Returning you safely to the harbor.")}
end
function R.Start(opts)
 opts=opts or {}
 local player=opts.Player or game:GetService("Players").LocalPlayer
 local rs=opts.ReplicatedStorage or game:GetService("ReplicatedStorage")
 local guiService=opts.GuiService or game:GetService("GuiService")
 local input=opts.Input or game:GetService("UserInputService")
 local schedule=opts.Delay or task.delay
 local root,card,title,body,retry=nil,nil,nil,nil,nil
 local connections={};local alive=true;local pending=nil;local buttonConnection=nil
 local function make(k,parent,props)
  local o=Instance.new(k);for key,val in pairs(props)do o[key]=val end;o.Parent=parent;return o
 end
 local function add(signal,fn)connections[#connections+1]=signal:Connect(fn)end
 local function gone()
  if root then
   if buttonConnection then buttonConnection:Disconnect();buttonConnection=nil end
   if guiService.SelectedObject==retry then guiService.SelectedObject=nil end
   root:Destroy();root=nil;card=nil;title=nil;body=nil;retry=nil
  end
 end
 local refresh
 local function build()
  root=make("ScreenGui",player:WaitForChild("PlayerGui"),{Name="TempestTideReturn",DisplayOrder=2000,ResetOnSpawn=false,IgnoreGuiInset=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
  local scrim=make("Frame",root,{Name="ReturnScrim",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.fromRGB(7,26,34),BackgroundTransparency=.05,BorderSizePixel=0,Active=true})
  card=make("Frame",scrim,{Name="ReturnCard",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.new(.86,0,0,190),BackgroundColor3=Color3.fromRGB(16,49,60),BorderSizePixel=0,Active=true})
  make("UISizeConstraint",card,{MaxSize=Vector2.new(480,190)})
  make("UICorner",card,{CornerRadius=UDim.new(0,12)})
  make("UIStroke",card,{Color=Color3.fromRGB(213,180,105),Thickness=2})
  title=make("TextLabel",card,{Name="Title",Position=UDim2.fromOffset(12,10),Size=UDim2.new(1,-24,0,42),BackgroundTransparency=1,Font=Enum.Font.GothamBlack,TextColor3=Color3.fromRGB(255,251,232),TextSize=24,TextScaled=true})
  make("UITextSizeConstraint",title,{MinTextSize=15,MaxTextSize=24})
  body=make("TextLabel",card,{Name="Message",Position=UDim2.fromOffset(16,55),Size=UDim2.new(1,-32,0,64),BackgroundTransparency=1,Font=Enum.Font.GothamMedium,TextColor3=Color3.fromRGB(223,239,232),TextSize=16,TextScaled=true,TextWrapped=true})
  make("UITextSizeConstraint",body,{MinTextSize=12,MaxTextSize=16})
  retry=make("TextButton",card,{Name="RetryReturn",AnchorPoint=Vector2.new(.5,1),Position=UDim2.new(.5,0,1,-12),Size=UDim2.new(.72,0,0,48),BackgroundColor3=Color3.fromRGB(42,143,149),BorderSizePixel=0,Font=Enum.Font.GothamBlack,TextColor3=Color3.new(1,1,1),TextSize=18,Text="RETRY RETURN",AutoButtonColor=true,Selectable=false,Visible=false})
  make("UICorner",retry,{CornerRadius=UDim.new(0,8)});make("UIStroke",retry,{Color=Color3.fromRGB(6,23,34),Thickness=2})
  buttonConnection=retry.Activated:Connect(function()
   local state=R.Read(player)
   if not alive or not state or state.State~="Retry" or pending~=nil then return end
   local folder=rs:FindFirstChild("VoyageRemotes");local remote=folder and folder:FindFirstChild("RetryReturn")
   if not remote or not remote:IsA("RemoteEvent")then body.Text="Return service unavailable. Try again shortly.";return end
   local mark={Attempt=state.Attempt,Reason=state.Reason};pending=mark
   retry.Text="REQUESTING…";retry.Active=false;retry.Selectable=false
   local ok=pcall(function()remote:FireServer()end)
   if not ok then pending=nil;refresh();body.Text="Return request unavailable. Try again.";return end
   schedule(3,function()if alive and pending==mark then pending=nil;refresh()end end)
  end)
 end
 refresh=function()
  if not alive then return end
  local state=R.Read(player)
  if not state then pending=nil;gone();return end
  if pending and (pending.Attempt~=state.Attempt or pending.Reason~=state.Reason or state.State~="Retry")then pending=nil end
  if not root then build()end
  title.Text=if state.State=="Retry"then "RETURN INTERRUPTED"else "RETURNING TO HARBOR"
  body.Text=state.Message
  local canRetry=state.State=="Retry"and pending==nil
  retry.Visible=state.State=="Retry";retry.Active=canRetry;retry.Selectable=canRetry
  retry.Text=if pending then "REQUESTING…"else "RETRY RETURN"
  if canRetry and input.GamepadEnabled then
   local ok,last=pcall(function()return input:GetLastInputType()end)
   if ok and string.find(tostring(last),"Gamepad",1,true)then guiService.SelectedObject=retry end
  elseif guiService.SelectedObject==retry then guiService.SelectedObject=nil end
 end
 -- Server writes reason/message/attempt first, then Status. Listen to the
 -- committed Status plus same-state attempt changes and initial replication.
 for _,name in ipairs({"VoyageReturnStatus","VoyageReturnReason","VoyageReturnMessage","VoyageReturnAttempt"})do
  add(player:GetAttributeChangedSignal(name),function()refresh()end)
 end
 refresh()
 local handle={}
 function handle:Destroy()
  alive=false;pending=nil;for _,c in ipairs(connections)do c:Disconnect()end;connections={};gone()
 end
 function handle:GetGui()return root end
 return handle
end
return R
