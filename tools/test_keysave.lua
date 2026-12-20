-- lua5.4 tools/test_keysave.lua Eclipse.lua
local src=assert(io.open(arg[1])):read("a")
local function slice(a,b)
    local i=assert(src:find(a,1,true))
    return src:sub(i,assert(src:find(b,i,true))-1)
end
local function copy(v)
    if type(v)~="table" then return v end
    local o={}
    for k,x in pairs(v) do o[k]=copy(x) end
    return o
end
local files,values,queue={},{},{}
local fail,alerts=false,0
local env=setmetatable({Pup={},_G={},SETTINGS={ConfigFile="cfg"},genv={},
    validatePrefix=function()return true end, warn=function()end,
    HttpService={JSONEncode=function(_,v)
        values[#values+1]=copy(v)
        return tostring(#values)
    end,JSONDecode=function(_,s)return copy(assert(values[tonumber(s)])) end},
    isfile=function(p)return files[p]~=nil end,
    readfile=function(p)return assert(files[p]) end,
    writefile=function(p,v)if not fail then files[p]=v end end,
    task={delay=function(_,f)table.insert(queue,f)end,wait=function()end},
    note=function()alerts=alerts+1 end,
    math=setmetatable({clamp=function(n,a,b)return math.max(a,math.min(b,n)) end},{__index=math})
},{__index=_G})
local function drain() while #queue>0 do table.remove(queue,1)() end end
assert(load(slice("function Pup.installKeyStore","-- Builds the Reanimate panel"),"store","t",env))()
local function restart()
    local r={playBinds={point="None",drive="LeftAlt"},speedBinds={},favKeybinds={},
        savedReanimKeybinds={},customItems={},favsItems={},globalItems={},
        PLAY_BINDS_FILE="play",SPEED_BINDS_FILE="speed",REANIM_KEYBINDS_FILE="keys"}
    env._G._pup_reanimState=r
    env.Pup.installKeyStore(r)
    return r
end
local path="Eclipse/preloaded/Blue_Moon.lua"
files[path]="anim"
files.keys=env.HttpService:JSONEncode({["Blue Moon"]="E",Late="J",Other="K"})
local r=restart()
assert(r.favKeybinds.E.url==path)
r.favKeybinds.K={name="Title",url=path}
r.favKeybinds.E=nil
r.saveReanimKeybinds()
local data=env.HttpService:JSONDecode(files.keys)
assert(data.Late=="J" and data.Title=="K" and not data.Other and not data["Blue Moon"])
r.playBinds.point="Q"
r.playBinds.drive="None"
r.speedBinds={{key="V",speed=25},{fresh=true}}
fail=true
r.savePlayBinds()
r.saveSpeedBinds()
fail=false
r.playBinds.point="W"
r.savePlayBinds()
drain()
r=restart()
assert(r.playBinds.point=="W" and r.playBinds.drive=="None")
assert(#r.speedBinds==1 and r.speedBinds[1].key=="V" and r.speedBinds[1].speed==25)
assert(r.favKeybinds.K.url==path and r.savedReanimKeybinds.Late=="J")
r.customItems={{name="Late"}}
r.favKeybinds.K=nil
r.saveReanimKeybinds()
assert(not next(env.HttpService:JSONDecode(files.keys)))
fail=true
r.savePlayBinds()
drain()
assert(alerts==1)
fail=false
local config=assert(load(slice("local cfgSave, cfgLoad","-- the command bar key's default").."return cfgSave","config","t",env))
local function reload()
    env.Cfg={prefixes={"."},uiKey="RightControl",barKey="LeftAlt"}
    return config()
end
local save=reload()
env.Cfg.hubBinds={B="point"}
env.Cfg.barKey=""
env.Cfg.uiKey="P"
fail=true
save(true)
fail=false
drain()
save=reload()
assert(env.Cfg.barKey=="" and env.Cfg.uiKey=="P" and env.Cfg.hubBinds.B=="point")
env.Cfg.hubBinds.B=nil
save(true)
reload()
assert(not env.Cfg.hubBinds.B)
files.cfg="bad"
save(true)
drain()
assert(files.cfg=="bad")
print("Restart, legacy preload, pending scan, replacement, deletion, playback, speed, config and retry passed")
