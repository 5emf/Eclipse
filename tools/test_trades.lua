-- Exercise the shipped trade UI with a fake ledger. No network or session file.
local src=assert(io.open(arg[1] or "Eclipse.lua")):read("*a")
local function block(first,last)
    local a=assert(src:find(first,1,true))
    return src:sub(a,assert(src:find(last,a+1,true))-1)
end
local calls,files,widgets={},{},{}
local function make(kind,props,parent)
    local w=props or {}
    w.Parent,w.kind,w.children=parent,kind,{}
    if parent and parent.children then table.insert(parent.children,w) end
    function w:IsA(k) return k=="GuiObject" and self.kind~="UIListLayout" end
    function w:GetChildren() return self.children end
    function w:Destroy() self.deleted=true end
    function w:GetPropertyChangedSignal() return {Connect=function(_,fn) self.changed=fn end} end
    table.insert(widgets,w)
    return w
end
local function find(fragment)
    for i=#widgets,1,-1 do
        local w=widgets[i]
        if not w.deleted and (w.placeholder==fragment or (w.click and w.Text:find(fragment,1,true))) then return w end
    end
    error("No widget "..fragment)
end
local function press(text) find(text).click() end
local session=string.rep("a",64)
local stock,review,rolls,offers={},nil,0,{}
local history={{src="42",dst="23",id=2,give_id="reaper",give_n=1,get_id="fire",get_n=3,status="completed",completed=1797500000000}}
local gone={}
local function mock(o)
    local b=o.Body
    assert(o.Method=="POST" and b.action=="playerTrade" and b.uid=="23")
    table.insert(calls,b)
    local function ok(data) return {StatusCode=200,Body=data} end
    if b.op=="values" then return ok({values={fire=234},samples={fire=1}}) end
    if b.op=="pair" then assert(b.code=="abc");return ok({session=session}) end
    assert(b.session==session)
    if b.op=="state" then
        local copy={}
        for id,n in pairs(stock) do copy[id]=n end
        return ok({stock=copy,tradedAway=gone,rolls=rolls,remaining={3,10,30},review=review,offers=offers,history=history})
    elseif b.op=="report" then
        assert(b.id==2 and b.reason=="Incorrect details")
        return ok({ok=true})
    elseif b.op=="import" then
        assert(b.stock.sonar_star==5 and not b.stock.reaper and not b.stock.bogus)
        review="pending"
        return ok({})
    elseif b.op=="roll" then
        assert(b.sequence==rolls)
        rolls=rolls+1
        stock.fire=(stock.fire or 0)+1
        if rolls==2 then return nil end -- lost response
        return ok({rolls=rolls,sku="fire",n=stock.fire})
    elseif b.op=="inventory" then
        assert(b.target=="42")
        return ok({stock={reaper=1}})
    elseif b.op=="offer" then
        assert(b.give=="fire" and b.take=="reaper" and b.giveN==1 and b.takeN==1 and b.target=="42")
        offers={{id=1,src="23",dst="42",give_id=b.give,get_id=b.take,give_n=1,get_n=1,status="open"}}
        return ok({id=1})
    elseif b.op=="cancel" then assert(b.id==1);offers={};return ok({}) end
    error("Unexpected request")
end
local L={enforce=function() end,whitelisted=function() return false end,niceName=tostring}
local env=setmetatable({
    plr={UserId=23},UIAPI={Library=L,Rarity={commas=tostring}},cleanups={},L=L,
    AuraSync={ownerOnly=function(id) return id=="reaper" end,isAuraOwner=function() return false end,owns=function() return false end},
    TagSync={request=mock},HttpService={JSONEncode=function(_,t)return t end,JSONDecode=function(_,t)return t end},
    task={defer=function() end,spawn=function(fn)fn()end},cfgSave=function()end,
    Cfg={rng={owned={sonar_star=5,reaper=1,bogus=4}}},
    isfile=function(path)return files[path]~=nil end,readfile=function(path)return files[path]end,
    writefile=function(path,str)files[path]=str end,
    UDim2={fromOffset=function()end,new=function()end},UDim={new=function()end},
    Enum={AutomaticSize={},SortOrder={},TextXAlignment={}},PAL={},make=make,corner=function()end,
    label=function(p,o)return make("Label",o,p) end,
    uiButton=function(p,t,_,_,fn) return make("Button",{Text=t,click=fn},p) end,
    uiBox=function(p,_,_,desc,t)return make("Box",{placeholder=desc,Text=t or ""},make("Frame",{},p))end
},{__index=_G})
local client=assert(load(block("-- Aura trade client.","-- AURA RNG:"),"trades","t",env))
client()
env.Aura={exclusive={}}
assert(load(block("    function L.rolled(id)","    -- the library is only as wide"),"library","t",env))()
local T=env.UIAPI.Trades
assert(not T.paired() and not L.owned("reaper"))
assert(T.price("fire")=="Base 100 pts")
T.prices()
assert(T.price("fire")=="≈ 234 pts")
T.buildPage(make("Frame",{Visible=true},{}),640)
local input=find("Owner-issued code")
input.Text=" abc "
press("Remember device")
press("Pair account")
assert(input.Text=="" and T.paired() and T.state and files["Eclipse-trades-23.txt"]==session)
press("Submit old rolls");assert(not review)
press("Submit old rolls");assert(T.review=="pending")
env.UIAPI.RNG={list={}}
stock.sonar_star=5;review="approved"
T.refresh()
assert(T.count("sonar_star")==5 and not env.UIAPI.RNG.list)
env.UIAPI.RNG.list={}
assert(T.roll().first and T.count("fire")==1 and not env.UIAPI.RNG.list)
assert(not T.roll() and not T.rolls)
assert(T.roll().n==3 and T.count("fire")==3)
find("Other player's Roblox user ID").Text="42"
press("View inventory")
press("fire  ×")
press("reaper *")
press("Send offer");assert(#offers==0)
press("Send offer");assert(#offers==1)
press("Cancel");press("Cancel");assert(#offers==0)
press("Trade History")
press("Report scam")
find("What happened? Leave out passwords and codes.").Text="Incorrect details"
press("Submit report")
assert(history[1].report_status=="open")
stock={reaper=1}
T.refresh()
assert(L.owned("reaper") and not L.owned("sonar_star"))
client()
T=env.UIAPI.Trades
assert(T.paired() and T.refresh() and T.count("sonar_star")==0)
T.forget()
assert(not T.paired() and not L.owned("reaper") and files["Eclipse-trades-23.txt"]=="")
print("PASS trade UI, prices, review, offer, cancellation, paired rolls, recovery and cache")

-- Permanent access and local copies cannot restore an exchanged last copy.
local removed={}
env.Aura={exclusive={},remove=function(_,id) removed[id]=true end}
env.AuraSync.owns=function() return true end
L.whitelisted=function() return true end
env.Cfg.myAura="reaper"
assert(T.pair("abc",true))
assert(T.refresh() and L.owned("reaper") and env.Cfg.myAura=="reaper")
stock={}; gone={reaper=true}
assert(T.refresh() and not L.owned("reaper") and T.count("reaper")==0)
assert(removed.reaper and env.Cfg.myAura==nil and L.owned("fire"))
T.forget()
assert(not L.owned("reaper"))
client()
T=env.UIAPI.Trades
assert(not L.owned("reaper"))
stock={reaper=2}; gone={}
assert(T.pair("abc",true) and T.refresh() and L.owned("reaper"))
stock.reaper=1
assert(T.refresh() and L.owned("reaper") and T.count("reaper")==1)
print("PASS final copy removed, no whitelist fallback, persistent lock, re-grant, partial trade")
