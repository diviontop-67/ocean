local Rules=require("../src/overhaul_world/WorldVisualBudgetRules")
local n=0
local function chk(x,m)n+=1;assert(x,m)end
for _,mobile in ipairs({true,false}) do
	for d=0,400,2 do
		for _,key in ipairs({"AquariumRoom_StarterHall","AquariumLocked_BrineGallery","AquariumTank_Apex","Decor_RiverPlant","Habitat_FreshRootArch_A","Habitat_ShelfGarden_A","HabitatFloor_Rootmaze","IslandPalm_A"}) do
			local state=Rules.Decision(key,d,mobile,true)
			chk(state=="Detailed" or state=="LOD1" or state=="Hidden","valid state")
			if key:match("^AquariumRoom") or key:match("^AquariumLocked") or key=="Habitat_FreshRootArch_A" or key:match("^HabitatFloor") then chk(state~="Hidden","navigation silhouette never removed") end
			local missing=Rules.Decision(key,d,mobile,false);chk(missing~="LOD1","missing LOD never faked")
		end
	end
end
chk(Rules.Cap(true)==24 and Rules.Cap(false)==48,"bounded local visual clones")
chk(Rules.Decision("AquariumRoom_StarterHall",150,true,true)=="LOD1","far room silhouette")
chk(Rules.Decision("AquariumTank_Apex",115,true,true)=="Hidden","distant interior unloaded visually")
chk(Rules.Decision("AquariumTank_Apex",20,true,true)=="Detailed","close exhibit preserves hero asset")
chk(Rules.Decision("AquariumRoom_ApexHall",23,true,true)=="Detailed","inside own largest room keeps full detail")
chk(Rules.Decision("AquariumRoom_ApexHall",56,true,true)=="LOD1","neighbouring room retains silhouette without high-cost detail")
chk(Rules.Decision("Decor_ReefCoral",20,true,false)=="Detailed","near actual decoration remains")
chk(Rules.Decision("Decor_ReefCoral",45,true,false)=="Hidden","distant high-cost no-LOD decoration culled")
chk(Rules.Decision("AquariumRoom_ApexHall",41,true,true,"Detailed")=="Detailed","room detailed hysteresis")
chk(Rules.Decision("AquariumRoom_ApexHall",39,true,true,"LOD1")=="LOD1","room low-detail hysteresis")
chk(Rules.Decision("AquariumRoom_ApexHall",50,true,true,"Detailed")=="LOD1","true distance switches low detail")
chk(Rules.Decision("AquariumRoom_ApexHall",32,true,true,"LOD1")=="Detailed","true approach restores near detail")
local s,o,k=Rules.BudgetState("AquariumRoom_ApexHall","LOD1",24,32,true)
chk(s=="LOD1" and o==24 and k==33,"mandatory silhouette low detail retains reserved capacity after optional budget full")
s,o,k=Rules.BudgetState("Habitat_ShelfGarden_A","LOD1",24,32,true)
chk(s=="Hidden" and o==24 and k==32,"optional budget kept bounded")
s,o,k=Rules.BudgetState("AquariumRoom_ApexHall","LOD1",24,64,true)
chk(s=="Detailed" and k==64,"finite structural overflow never erases room")
print("V12 visual budgets: "..n.." checks passed")
