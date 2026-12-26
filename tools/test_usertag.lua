-- lua5.4 tools/test_usertag.lua Eclipse.lua
local src=assert(io.open(arg[1] or "Eclipse.lua","rb")):read("a")
local function slice(first,last)
    local a=assert(src:find(first,1,true),first)
    return src:sub(a,assert(src:find(last,a+#first,true),last)-1)
end
local self={Name="Self",UserId=101,Character={}}
local newcomer={Name="Joined",UserId=102,Character={}}
local bystander={Name="Guest",UserId=103,Character={}}
local owner={Name="Owner",UserId=104,Character={}}
local players={self,newcomer,bystander,owner}
local default={name="User Tag",text="Eclipse User",members={}}
local custom={name="Owner Tag",members={"104"}}
local cfg={tagDefs={default,custom}}
local tags={gui={},builtinDefault={isDefault=true,name="User Tag"},ui={current=default}}
local events,changes,saves={},0,0
local env=setmetatable({
    SETTINGS={},Cfg=cfg,plr=self,Tags=tags,genv={EclipseActive=true},
    Players={GetPlayers=function() return players end},
    UIAPI={syncFns={taglist=function() changes=changes+1 end}},
    cfgSave=function() saves=saves+1 end,
    task={defer=function(fn) fn() end},
},{__index=_G})
local function run(code) return assert(load(code,"usertag","t",env))() end
run(slice("function Tags.reindex()", "-- The default tag") ..
    slice("SETTINGS.DefaultTagName = SETTINGS.DefaultTagName","function Tags.findDef(name)"))
tags.reindex()
assert(tags.defFor(self)==default and tags.defFor(bystander)==nil)
env.Presence={running=true,online={},peers={}}
run(slice("    Presence.SEEN_MAX = 3000","    local function endpoint()"))
function tags.refresh(uid) events[uid]=(events[uid] or 0)+1 end
run(slice("-- Self-rendering must not wait","\nPresence.start()"))
assert(events[101]==1 and cfg.userTagSeen["101"] and saves==1)
assert(#tags.defaultMembers()==1 and tags.defaultMembers()[1]==101)
env.Presence.setPeers({[102]=true,[104]=true})
assert(tags.defFor(newcomer)==default and tags.defFor(owner)==custom)
assert(events[102]==1 and not events[104] and not events[103])
assert(changes==1 and saves==2 and not cfg.userTagSeen["104"])
env.Presence.setPeers({[102]=true,[104]=true})
assert(changes==1 and events[102]==1 and saves==2)
env.Presence.setPeers({})
assert(tags.defFor(newcomer)==default and not tags.defFor(bystander))
local members=tags.defaultMembers()
assert(#members==2 and members[1]==101 and members[2]==102 and #default.members==0)
-- Run the actual list renderer with a named default from tags.json.
local rows={}
env.row=function(list,text) rows[list]=rows[list] or {};table.insert(rows[list],text) end
env.clear=function(list) rows[list]={} end
env.tagsList,env.memberList,env.selLbl=1,2,{}
env.select=function() end
env.table=setmetatable({find=function(t,v) for i,item in ipairs(t) do if item==v then return i end end end},{__index=table})
function tags.memberName(uid) return tostring(uid) end
run(slice("    refresh = function()\n        local cur = Tags.ui.current","        clear(playerList)").."end")
env.refresh()
assert(#rows[1]==2 and #rows[2]==2 and rows[2][2]=="102")
table.insert(custom.members,"102")
tags.reindex();env.refresh()
assert(tags.defFor(newcomer)==custom and not cfg.userTagSeen["102"] and #rows[2]==1)
local flagged={name="Flagged",members={},isDefault=true}
cfg.tagDefs={custom,flagged}; tags.reindex()
assert(tags.defFor(self)==flagged and tags.defFor(owner)==custom)
cfg.tagDefs={custom};tags.reindex()
assert(tags.defFor(self)==tags.builtinDefault and not tags.defFor(bystander))
print("Self before sync, remembered peer, live editor, custom priority, bystander exclusion and default fallback passed")

-- Late Head and respawn repair still run when CoreGui cannot be listed.
do
    local head
    local char={}
    function char:FindFirstChild(name) if name=="Head" then return head end end
    function char:FindFirstChildOfClass() return nil end
    env.game={GetService=function() error("CoreGui denied") end}
    env.Aura={state={}}
    env.UIAPI.visibleChar=function() return nil end
    tags.view={}
    function tags.build(p,c)
        assert(p==self and c==char)
        tags.gui[p.UserId]={Parent=true,Adornee=head}
        tags.view[p.UserId]={def=tags.defFor(p)}
    end
    players={self}
    self.Character=char
    local keep=run(slice("    local function keep()", "    task.spawn(function()").."return keep")
    keep()
    assert(not tags.gui[101])
    head={IsDescendantOf=function() return true end}
    keep()
    local gui=assert(tags.gui[101])
    keep()
    assert(gui==tags.gui[101],"healthy tags rebuilt every tick")
    head={IsDescendantOf=function() return true end}
    keep()
    assert(tags.gui[101].Adornee==head and tags.gui[101]~=gui)
    cfg.tagDefs={default};tags.reindex()
    keep()
    assert(tags.view[101].def==default)
    print("Delayed local head, inaccessible CoreGui, respawn and late style recovery passed")
end

do
    local attempts,done=0,0
    tags.assets,tags.pending={},{}
    env.task.spawn=function(fn) fn() end
    env.resolveImageSource=function() attempts=attempts+1;error("unavailable") end
    run(slice("function Tags.asset(src, onReady)","-- Same move as"))
    for i=1,5 do tags.asset("missing",function() done=done+1 end) end
    assert(attempts==1 and done==1 and not tags.pending.missing and tags.assets.missing==false)
    print("Image errors release waiting tags without a retry loop")
end
