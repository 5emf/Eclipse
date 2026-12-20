-- lua5.4 tools/test_rng_stress.lua Eclipse.lua
-- Exercise the production roll page under a deterministic task scheduler.
local src=assert(io.open(arg[1] or "Eclipse.lua")):read("a")
local start=assert(src:find(";(function()",src:find("-- AURA RNG:",1,true),true))
local code=src:sub(start,assert(src:find("function H.trade()",start,true))-1)
local queue,callbacks,buttons={},{},{}
local created,sounds,spins,saves,reads,clock=0,0,0,0,0,0
local function spawn(fn,...)
    local args={...}
    queue[#queue+1]=coroutine.create(function()fn(table.unpack(args))end)
end
local function step()
    local co=assert(table.remove(queue,1),"no worker")
    local ok,msg=coroutine.resume(co)
    assert(ok,msg)
    if coroutine.status(co)~="dead" then queue[#queue+1]=co end
end
local function drain()
    for i=1,20 do if #queue==0 then return end;step()end
    error("worker still running")
end
local function signal()
    return {Connect=function(_,fn)
        callbacks[fn]=true
        return {Disconnect=function() callbacks[fn]=nil end}
    end}
end
local function count()
    local n=0
    for _ in pairs(callbacks)do n=n+1 end
    return n
end
local task={spawn=spawn,defer=spawn,wait=coroutine.yield,delay=function(_,fn)spawn(fn)end}
local function make(kind,o,parent)
    created=created+1
    if kind=="Sound" then sounds=sounds+1 end
    o.Parent=parent
    o.MouseButton1Click={Connect=function(_,fn)o.click=fn end}
    function o:Destroy()
        assert(self.Parent,"destroy twice")
        self.Parent=nil
        if kind=="Sound" then sounds=sounds-1 end
    end
    function o:Play()end
    function o:Stop()end
    return o
end
local function button(f,name,_,pos,fn)
    local b=make("TextButton",{Text=name},f)
    b.click=fn
    buttons[name]=b
    return b
end
local function xy(x) return setmetatable({X={Offset=x}},{__add=function(a)return a end}) end
local function empty()return {}end
local enum=setmetatable({},{__index=function(_,k)return k end})
local paired,server,fail,network=false,0,false,false
local cfg={rng={rolls=0,owned={}},rngAutoEquip=false}
local models={}
for i=1,250 do
    local id="model"..i
    models[i]={name=id,id=id,odds=10000}
    cfg.rng.owned[id]=1
end
local T={price=function()return "10" end,paired=function()return paired end,
    count=function(id) reads=reads+1;return cfg.rng.owned[id] or 0 end}
function T.roll()
    if network then task.wait() end
    if fail then return nil,"network error" end
    server=server+1;T.rolls=server
    return {sku="model1",rolls=server,first=false}
end
local ui={Rarity={commas=tostring},Trades=T,Library={models=models,rolled=function()return false end}}
local tweenError=false
local env=setmetatable({UIAPI=ui,AuraSync={ownerOnly=function()return false end},PAL={},Cfg=cfg,
    Color3={fromRGB=empty,new=empty,fromHSV=empty},Enum=setmetatable({},{__index=function()return enum end}),
    os={clock=function()return clock end},NumberSequence={new=empty},NumberSequenceKeypoint={new=empty},
    UDim2={new=xy,fromOffset=xy,fromScale=xy},Vector2={new=xy},TweenInfo={new=empty},
    game={GetService=empty},plr={UserId=1},gethui=empty,genv={EclipseActive=true},cleanups={},
    make=make,corner=empty,label=function(p,o)return make("TextLabel",o,p)end,uiButton=button,
    cfgSave=function()saves=saves+1 end,warn=function(msg)assert(tweenError,msg)end,
    task=task,RunService={RenderStepped=signal()},
    TweenService={Create=function(_,o,_,goal)
        return {Play=function()
            if not (goal.Position and o.ClipsDescendants==nil and not o.Rotation) then return end
            if tweenError then error("simulated interrupted spin") end
            spins=spins+1
            for i=1,18 do
                clock=clock+.05
                o.Position=xy(goal.Position.X.Offset*i/18)
                for fn in pairs(callbacks)do fn()end
            end
        end,Cancel=empty,Destroy=empty}
    end}
},{__index=_G})
local fired
local f={Parent=true,Visible=true,GetPropertyChangedSignal=function()return {Connect=function(_,cb)fired=cb end}end}
assert(load(code,"rng","t",env))()
local G=ui.RNG
G.loaded=true
G.buildPage(f,800,540)
drain()
local auto=buttons["Auto roll: off"].click
ui.Library.loading=true
auto();step()
assert(cfg.rng.rolls==0)
auto();drain()
ui.Library.loading=false
assert(cfg.rng.rolls==0 and not G.rolling)
local bonusCalls=0
local pick=G.pick
G.pick=function(list,u,luck)
    if luck==3 then bonusCalls=bonusCalls+1 end
    return pick(list,u,luck)
end
auto()
step();step()
local baseline,checks=created,reads
for i=1,1000 do
    step();step()
    assert(count()==0 and #queue==1 and sounds<=3)
end
assert(created==baseline and reads-checks<=2000)
assert(cfg.rng.rolls==1001 and saves==1001 and spins==1001 and bonusCalls==100)
print("PASS 1000 warmed-up rolls, 250 owned, "..(created-baseline).." new GUI/sound objects, "..(reads-checks).." inventory lookups")
auto();drain()
for i=1,80 do auto();step();auto();assert(count()==0);drain()end
auto();step();auto();auto()
for i=1,10 do step()end
assert(#queue==1 and count()<=1)
f.Visible=false;fired();drain()
assert(not G.auto and not G.rolling and count()==0)
local owned=0
for _,n in pairs(cfg.rng.owned)do owned=owned+n end
assert(owned==250+cfg.rng.rolls)
f.Visible=true;fired();drain()
paired,network=true,true
local localSaves=saves
auto();step()
f.Visible=false;fired();drain()
assert(server==1 and saves==localSaves and not G.rolling and count()==0)
f.Visible=true;fired();drain()
network=false
fail=true;auto();drain();assert(not G.auto and server==1)
fail=false;tweenError=true;auto();drain()
assert(not G.auto and not G.rolling and count()==0 and server==2)
tweenError=false
buttons.ROLL.click();step();step()
assert(count()==1)
f.Visible=false;fired();drain();assert(count()==0)
for _,fn in ipairs(env.cleanups)do fn()end
assert(sounds==0 and saves==localSaves)
print("PASS toggle churn, page close, committed inventory, late server response, errors, manual reveal and shutdown")
