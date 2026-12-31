--!nonstrict
-- Differential oracle mirrors the previous schema validation rules. No
-- persistence write, live services, inventory commands or native controls.
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local idsFields={'UnloadedIds','EscrowedIds','RecoveredIds','LostIds'}
local count=0;local function ck(v,msg)count+=1;assert(v,msg or 'check '..count)end
local function eq(a,b,msg)ck(a==b,(msg or 'parity')..': '..tostring(a)..' != '..tostring(b))end
local function oldValue(value,depth,budget)
 budget.Left-=1;if budget.Left<0 or depth>12 then return false end
 local kind=type(value)
 if kind=='string'then return #value<=2048 and utf8.len(value)~=nil end
 if kind=='boolean'then return true end
 if kind=='number'then return value==value and math.abs(value)<math.huge end
 if kind~='table'then return false end
 for key,v in pairs(value)do
  if not ((type(key)=='string'and #key<=128 and utf8.len(key)~=nil)or P.Int(key,1,4096))then return false end
  if not oldValue(v,depth+1,budget)then return false end
 end
 return true
end
local function oldReceipt(row,maxRev)
 if type(row)~='table'or type(row.Fingerprint)~='string'or #row.Fingerprint<1 or #row.Fingerprint>1200
  or utf8.len(row.Fingerprint)==nil or not P.Int(row.Revision,0,maxRev)or type(row.Result)~='table'then return false end
 local r=row.Result
 if r.Revision~=nil and r.Revision~=row.Revision then return false end
 if r.Sequence~=nil and not P.Int(r.Sequence,1,1e12)then return false end
 for _,field in ipairs({'SpecimenId','ReceiptId','RequestId'})do if r[field]~=nil and not P.Id(r[field])then return false end end
 for _,field in ipairs(idsFields)do
  local a=r[field]
  if a~=nil then
   if type(a)~='table'or #a>C.SpecimenCap then return false end
   local seen={};local c=0
   for i,id in pairs(a)do if not P.Int(i,1,#a)or not P.Id(id)or seen[id]then return false end;seen[id]=true;c+=1 end
   if c~=#a then return false end
  end
 end
 return oldValue(r,0,{Left=4096})
end
local function oldHistory(p)
 if type(p.Receipts)~='table'or type(p.ReceiptOrder)~='table'or #p.ReceiptOrder>P.MaxReceipts then return false end
 local order=p.ReceiptOrder;local seen={};local c=0;local previous=-1
 for i in pairs(order)do if not P.Int(i,1,#order)then return false end;c+=1 end
 if c~=#order then return false end
 for _,key in ipairs(order)do
  if not P.Id(key)or seen[key]then return false end
  local row=p.Receipts[key]
  if not oldReceipt(row,p.Revision)or row.Revision<previous then return false end
  local ownerSeq=string.match(key,'^owner:(%d+)$');local result=row.Result
  if ownerSeq then
   if result.Sequence~=nil and result.Sequence~=tonumber(ownerSeq)then return false end
   if result.RequestId~=nil then local prefix=result.RequestId..'|';if string.sub(row.Fingerprint,1,#prefix)~=prefix then return false end end
  end
  local serverId=string.match(key,'^server:(.+)$')
  if serverId and result.ReceiptId~=nil and result.ReceiptId~=serverId then return false end
  seen[key]=true;previous=row.Revision
 end
 local rows=0;for key in pairs(p.Receipts)do if not seen[key]then return false end;rows+=1 end
 return rows==#order
end
local function row(r,rev)local n=rev or 17;return {Fingerprint='fixture|test',Revision=n,Result=r}end
local function ids(n,prefix)
 local a={};for i=1,n do a[i]=(prefix or 'Specimen_9721_')..i end;return a
end
local function parity(r,expected)
 local a=oldReceipt(r,30);eq(P.ValidReceipt(r,30),a);if expected~=nil then eq(a,expected)end;return a
end
for _,v in ipairs({false,'bad',21,{},row({}),row({Sequence=0}),row({Revision=1}),row({SpecimenId='spaces forbidden'}),row({Detail=string.char(255)}),row({Detail=math.huge}),row({Detail={[4097]=true}})}::{any})do parity(v)end
for _,field in ipairs(idsFields)do
 for _,n in ipairs({0,1,17,1000,1001})do parity(row({[field]=ids(n)}),n<=1000)end
 for _,bad in ipairs({false,'string',{[0]='id'},{[2]='id'},{[1]='a',[3]='c'},{'a','a'},{string.char(255)},{string.rep('z',101)},{[1]='a',Extra='b'},{[1]='a',[-2]='b'}}::{any})do parity(row({[field]=bad}),false)end
end
-- Exact original node budget: root + four lists +4000 IDs =4005.
-- Generic nested nodes still count, including similarly named fields.
local full:any={};for _,field in ipairs(idsFields)do full[field]=ids(1000)end
for n=89,94 do local r=P.Copy(full);r.Extra={};for j=1,n do r.Extra[j]=true end;parity(row(r),1+4+4000+1+n<=4096)end
for depth=10,14 do local r:any={};local endNode=r;for _=1,depth do endNode.Nested={};endNode=endNode.Nested end;parity(row(r),depth<=12)end
parity(row({Nested={UnloadedIds={'a','a'}}}),true) -- nested generic field remains generic
local seed=54321;local function pick(n)seed=(seed*48271)%2147483647;return seed%n end
local function payload(depth)
 local r=pick(7)
 if depth>=3 or r<3 then
  if r==0 then return pick(100)
  elseif r==1 then return 'source:'..pick(100)
  elseif r==2 then return pick(2)==0 else return 0 end
 end
 local a={}
 for i=1,pick(7)do a[if r==3 then i else 'Field'..i]=payload(depth+1)end
 return a
end
for i=1,1500 do
 local r:any={Extra=payload(0)}
 if pick(2)==0 then r[idsFields[1+pick(4)]]=ids(pick(20),'synthetic-id-')end
 if pick(3)==0 then r.SpecimenId='Specimen_9721_'..pick(1000)end
 local mode=pick(11)
 if mode==0 then r[idsFields[1+pick(4)]]={'duplicate','duplicate'}
 elseif mode==1 then r.Extra={[4097]=true}
 elseif mode==2 then r.Sequence=0
 elseif mode==3 then r.Extra={Malformed=0/0}
 elseif mode==4 then r.RequestId='bad space'
 end
 parity(row(r))
end
-- Full current validator: exact retained source serials from top-level ID
-- arrays and scalar field, not foreign IDs, arbitrary nested strings or
-- decimal fragments. Profile history remains untouched on success/failure.
local uid=9721;local now=1800000000
local function profile()
 local p=P.New(uid,now,{Version=1,Status='Complete'})
 p.Revision=20;p.SpecimenHighWater=19;p.NextSpecimen=20
 p.Receipts={['owner:1']=row({Sequence=1,RequestId='fixture',SpecimenId='Specimen_9721_5'},1),['server:proof']=row({ReceiptId='proof',RecoveredIds={'Specimen_9721_19','Specimen_999_999999'},Extra={Nested='Specimen_9721_999999'}},2)}
 p.ReceiptOrder={'owner:1','server:proof'}
 return p
end
for _,mutate in ipairs({
 function(p)end,
 function(p)p.Receipts['owner:1'].Result.Sequence=2 end,
 function(p)p.Receipts['server:proof'].Result.ReceiptId='wrong'end,
 function(p)p.ReceiptOrder[3]=p.ReceiptOrder[2]end,
 function(p)p.ReceiptOrder[2]=nil end,
 function(p)p.Receipts.extra=row({},1)end,
 function(p)p.Receipts['server:proof'].Revision=0 end,
 function(p)p.Receipts['server:proof'].Result.RecoveredIds={'duplicate','duplicate'}end,
})do local p=profile();mutate(p);eq(P.ValidateHistory(p),oldHistory(p));local ok,reason=P.Validate(p,uid);eq(ok,oldHistory(p));if not ok then eq(reason,'InvalidHistory')end end
local p=profile();ck(P.Validate(p,uid));eq(P.HighestKnownSpecimenSerial(p),19);p.SpecimenHighWater=18
local ok,why=P.Validate(p,uid);ck(not ok);eq(why,'SpecimenHighWaterRegression')
p=profile();p.SpecimenHighWater=19;p.NextSpecimen=19;ok,why=P.Validate(p,uid);ck(not ok);eq(why,'SpecimenCounterRegression')
p=profile();p.Receipts['server:proof'].Result.RecoveredIds={'Specimen_9721_100'};p.SpecimenHighWater=40;p.NextSpecimen=41
ok,why=P.Validate(p,uid);ck(not ok);eq(why,'SpecimenHighWaterRegression');local reconciled=P.Reconcile(p,uid,now);ck(reconciled);eq(reconciled.SpecimenHighWater,100);eq(reconciled.NextSpecimen,101);eq(p.NextSpecimen,41)
-- Aligned-current fast path preserves original legacy repair and validation
-- failure order. Exhausted surviving serial is never repaired or discarded.
for _,case in ipairs({
 {High=19,Next=20,Serial=19,ExpectedHigh=19,ExpectedNext=20},
 {High=19,Next=20,Serial=21,ExpectedHigh=21,ExpectedNext=22},
 {High=2,Next=20,Serial=19,ExpectedHigh=19,ExpectedNext=20},
 {High=19,Next=10,Serial=19,ExpectedHigh=19,ExpectedNext=20},
 {High=19,Next=20,Serial=1000000000000,Reason='SpecimenCounterExhausted'},
 {High=19,Next=20,Serial=19,InvalidCoins=true,Reason='InvalidEconomy'},
 {High=19,Next=20,Serial=1000000000000,InvalidCoins=true,Reason='SpecimenCounterExhausted'},
})do
 local q=profile();q.SpecimenHighWater=case.High;q.NextSpecimen=case.Next
 q.Receipts['server:proof'].Result.RecoveredIds={'Specimen_9721_'..string.format('%.0f',case.Serial)}
 if case.InvalidCoins then q.Coins=-1 end
 local recovered,cause=P.Reconcile(q,uid,now);if case.Reason then eq(recovered,nil);eq(cause,case.Reason)else ck(recovered);eq(recovered.SpecimenHighWater,case.ExpectedHigh);eq(recovered.NextSpecimen,case.ExpectedNext)end
end
print('Exact receipt and high-water validation differential parity: '..count..' checks; unchanged schema and history')
