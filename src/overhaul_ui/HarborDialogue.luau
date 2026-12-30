--!nonstrict
-- Presentation only. A choice may reveal a view, never issue a purchase.
local Dialogue={}
local function role(first,again,shop,help,goal,success,locked,bye)
 return {First=first,Return=again,Shop=shop,Help=help,Goal=goal,Success=success,
  Locked=locked,Goodbye=bye,LowCoins="A few more coins first.",Options={shop,"Any tips?","Leave"}}
end
Dialogue.Roles={
 FrameDealer=role("Ready for a new sub?","Back for a test fit?","Browse subs","Compare cargo space before you choose.","Start with your own sub.","Your fleet is ready.","Check the frame requirements.","Safe diving!"),
 FrameEngineer=role("Let's tune your sub.","How did it handle?","Check level","Trips earn frame XP.","Check your XP first.","All tuned up!","Check your rank and XP.","Smooth sailing!"),
 UtilityDealer=role("Need a little extra range?","How are those modules?","View modules","Check what fits your frame.","Look for an affordable module.","Your modules are ready.","Try a compatible frame.","Enjoy the dive!"),
 GearDealer=role("Let's check your gear.","Back from the reef?","Upgrade gear","Pick gear you already own.","Choose your equipment.","That's ready to go.","Check your equipment first.","See you topside!"),
 AquariumContractor=role("Let's build your aquarium.","How's the gallery?","Build aquarium","Finish the next highlighted piece.","Finish your tank and entrance.","Nice work, builder!","Finish the earlier pieces first.","See you at the tanks!"),
}
function Dialogue.begin(model,id,seen,character)
 local roleData=Dialogue.Roles[id]
 if not roleData or not model.Merchant or model.Merchant.Accepted~=true or not model:merchantValid(id) then return nil end
 local tutorial=model:tutorial()
 local guided=tutorial and (tutorial.Target==id or (id=="AquariumContractor" and tutorial.Target=="OwnAquariumContractor"))
 local line=if guided then roleData.Goal elseif seen[id] then roleData.Return else roleData.First
 seen[id]=true
 return {Id=id,Role=roleData,Line=line,Character=character,Motion="greet",Panel=model.MerchantPanels[id]}
end
function Dialogue.valid(d,model,character)
 return d~=nil and not d.Closed and character==d.Character and model.Panel==d.Panel and model:merchantValid(d.Id)
end
function Dialogue.choose(d,model,character,option)
 if not Dialogue.valid(d,model,character) or model.Pending or d.Browsing then return nil end
 if option=="help" then d.Line=d.Role.Help;d.Motion="point"
 elseif option=="shop" then d.Browsing=true;d.Motion="listen"
 elseif option=="leave" then d.Closed=true;d.Motion="idle"
 else return nil end
 return option
end
function Dialogue.feedback(id,ack)
 local r=Dialogue.Roles[id]
 if not r then return nil end
 return if ack.Ok then r.Success elseif ack.Reason=="InsufficientCoins" then r.LowCoins else r.Locked
end
return Dialogue
