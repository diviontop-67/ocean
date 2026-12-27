-- Optional exact git-pinned pre-compatibility executable proof. Run with the
-- genuine fixture envelope exported by test_v12_zebra_extension.luau.
-- Requires full history (no user data or Roblox stores).
local proc=require("@lune/process");local fs=require("@lune/fs");local serde=require("@lune/serde");local luau=require("@lune/luau")
local CurrentP=require("../src/aquarium/AquariumProfile");local CurrentStore=require("../src/aquarium/ProfileStore")
local CurrentRules=require("../src/aquarium/AquariumRules");local CurrentFish=require("../src/subcapture/CreatureCatalog")
local oldCommit="807398ca4871a8a07fbf3cf486e75b45e4bc161a"
local modulePaths={CreatureCatalog="src/subcapture/CreatureCatalog.luau",AquariumCatalog="src/aquarium/AquariumCatalog.luau",AquariumProfile="src/aquarium/AquariumProfile.luau",
 AquariumRules="src/aquarium/AquariumRules.luau",ProfileStore="src/aquarium/ProfileStore.luau",GearCatalog="src/aquarium/GearCatalog.luau",
 LateAquariumGrowth="src/aquarium/LateAquariumGrowth.luau",RetentionQuestRules="src/aquarium/RetentionQuestRules.luau"}
local old={}
local function load(name)
 if old[name]then return old[name]end
 local out=proc.exec("git",{"show",oldCommit..":"..assert(modulePaths[name],name)})
 assert(out.ok,"full old source commit required: "..tostring(out.stderr))
 local result=luau.load(out.stdout,{environment={require=function(path)return load(assert(path:match("([^/]+)$")))end}})()
 old[name]=result;return result
end
local oldP=load("AquariumProfile");local oldStore=load("ProfileStore");local oldRules=load("AquariumRules")
assert(load("CreatureCatalog").Get("ZEBRAANGELFISH")==nil)
local f=serde.decode("json",fs.readFile(assert(proc.args[1],"actual fixture envelope path required")))
local now=f.Now;local n=0;local function check(b,m)n+=1;assert(b,m or tostring(n))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~="table"then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local uid=f.Uid;local target="User_"..uid;local db={Rows={[target]=CurrentP.Copy(f.Envelope)},Writes=0}
function db:GetAsync(k)return CurrentP.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)
 local prior=CurrentP.Copy(self.Rows[k]);fn(CurrentP.Copy(prior));local result=fn(prior)
 if result then self.Rows[k]=CurrentP.Copy(result);self.Writes+=1 end
 return CurrentP.Copy(result)
end
local token=0
local function make(lib)
 return lib.new({Backend=db,StoreName=lib.StoreName,Clock=function()return now end,Token=function()token+=1;return "prior-reader-"..token end,LegacyReader=function()return true,{Version=1,Status="Complete"}end})
end
local exactOld=make(oldStore);local snapshot=CurrentP.Copy(db.Rows[target]);local ok,why=exactOld:Acquire(uid)
check(not ok and (why=="InvalidSpecimen"or why=="InvalidFishIndex"),"prior exact source denies unknown new species")
check(db.Writes==0 and same(db.Rows[target],snapshot),"prior exact source cannot reset or overwrite")
local compatible=make(CurrentStore);check(compatible:Acquire(uid));check(compatible:Release(uid),"compatibility-disabled source reads and releases genuine new profile")
-- Prior exact source can still play legacy users, then its old lease loses
-- the race to a current compatible release. The completed newer Zebra save
-- cannot be overwritten by the stale prior process.
local other=uid+4000;local key="User_"..other
db.Rows[key]={Data=oldP.New(other,now,{Version=1,Status="Complete"})}
check(exactOld:Acquire(other));local prev=exactOld:Get(other);check(prev and prev.FishIndex.ZEBRAANGELFISH==nil)
now+=oldStore.LeaseSeconds+1
local current=make(CurrentStore);check(current:Acquire(other))
CurrentFish.ZebraEnabled=true
local saved,receipt=current:Transact(other,"server:zebra-proof","genuine-enabled-fixture",function(p)
 return CurrentRules.SecureSpecimen(p,"ZEBRAANGELFISH","Standard","GUPPY-01",1,"Secure",now,nil,"proof:"..other..":1:trip:1")
end)
CurrentFish.ZebraEnabled=false
check(saved and receipt.SpecimenId~=nil)
local last=CurrentP.Copy(db.Rows[key]);local before=db.Writes
local stale=exactOld:Transact(other,"server:stale-prior","stale",function(p)p.Coins=0;return true,{}end)
check(not stale and db.Writes==before and same(last,db.Rows[key]),"actual prior expired token cannot touch new Zebra save")
check(current:Release(other))
print("PASS exact pre-extension commit "..oldCommit..": "..n.." actual prior-reader / stale lease assertions")
