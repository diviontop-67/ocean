local R=require('../src/overhaul_ui/OverhaulAquariumSpecimenStatusRules');local tests=0
local function check(v)tests+=1;assert(v,'failed '..tests)end
local c={PlotId='P1',PlotGeneration=8,PresentationRevision=22,FloorId='F03'}
local names={GUPPY='Guppy',DART='Dartfish'}
local function row(k,change)local r=table.clone(c);r.VisualKey=k;r.SpeciesId='GUPPY';r.Visible=true;for x,v in pairs(change or {})do r[x]=v end;return r end
local function health(k,change)local h=table.clone(c);h.Authority='AquariumCareHealthV1';h.VisualKey=k;h.SpeciesId='GUPPY';h.CurrentHealth=45;h.MaxHealth=60;for x,v in pairs(change or {})do h[x]=v end;return h end
local function opts(o)local cfg={Enabled=true,StreamReady=true,Mobile=true};for k,v in pairs(o or {})do cfg[k]=v end;return cfg end
check(R.NativeActivationAllowed==false and R.SourceOnly==true)
check(#R.build(c,{row('v1',{Featured=true})},names,nil,nil)==0)
check(#R.build(c,{row('v1',{Featured=true})},names,nil,opts({StreamReady=false}))==0)
check(#R.build(c,{row('v1',{Health=100,MaxHealth=100,Guard=100,Quality='Perfect'})},names,nil,opts())==0)
check(#R.build(c,{row('v1',{CurrentHealth=100,MaxHealth=100})},names,{v1=health('v1')},opts())==0)
local q=R.build(c,{row('v1',{Featured=true}),row('v2',{TreatActive=true}),row('v3',{Featured=true,TreatActive=true})},names,nil,opts());check(#q==3);check(q[1].Status=='Featured'and q[1].Health==nil);check(q[2].Status=='Treat active');check(q[3].Status=='Featured • Treat active')
for _,bad in ipairs({{PlotGeneration=7},{PresentationRevision=23},{FloorId='F04'},{PlotId='P2'},{SpeciesId='UNKNOWN'},{Visible=false},{VisualKey='bad key'}})do check(#R.build(c,{row('v1',bad)},names,nil,opts())==0)end
local valid=R.build(c,{row('v1')},names,{v1=health('v1')},opts({CareHealthEnabled=true}));check(#valid==1);check(valid[1].Health.Fraction==.75 and valid[1].Health.Text=='75%'and valid[1].Health.Band=='Good')
for _,bad in ipairs({{PlotGeneration=7},{PresentationRevision=23},{FloorId='F04'},{PlotId='P2'},{SpeciesId='DART'},{VisualKey='v3'},{Authority='CaptureGuard'},{CurrentHealth=0/0},{CurrentHealth=math.huge},{CurrentHealth=-1},{CurrentHealth=61},{MaxHealth=0},{MaxHealth=math.huge},{MaxHealth='60'}})do check(#R.build(c,{row('v1')},names,{v1=health('v1',bad)},opts({CareHealthEnabled=true}))==0)end
for n=0,60 do local a=R.readCareHealth(health('v1',{CurrentHealth=n}),R.scope(c),row('v1'),true);check(a and a.Fraction==n/60);check(a.Band==(if n/60<.25 then'Low'elseif n/60<.6 then'Attention'else'Good'))end
local rows={};for i=1,100 do rows[i]=row('v'..i,{Featured=true})end
check(#R.build(c,rows,names,nil,opts())==6);check(#R.build(c,rows,names,nil,opts({Mobile=false}))==12)
check(#R.build(c,{row('same',{Featured=true}),row('same',{Featured=true})},names,nil,opts())==1)
check(#R.build(c,{row('v1',{Featured=true})},{GUPPY=''},nil,opts())==0)
local result=R.build(c,{row('v1',{Featured=true,OwnerUserId=123,PrivateId='private',Price=100})},names,nil,opts());check(result[1].OwnerUserId==nil and result[1].PrivateId==nil and result[1].Price==nil)
print('Aquarium specimen status rules PASS',tests)
