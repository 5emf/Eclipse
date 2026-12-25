-- Offline integration. lua5.4 tools/test_owner_actions.lua Eclipse.lua
-- Use --luau to emit the same suite with the actual release functions inlined.
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local test = assert(io.open("tools/test_owner_actions.lua", "rb")):read("a")
local function slice(from, to)
    local a = assert(src:find(from, 1, true))
    return src:sub(a, assert(src:find(to, a, true)) - 1)
end
local pre, post = test:match("\n%-%- BEGIN MOCKS\n(.-)\n%-%- RELEASE CODE\n(.-)\n%-%- END MOCKS")
local suite = table.concat({
    pre,
    slice("local function canEditTags()", "------------------------------------------------------------------------\n-- Tag sync:"),
    slice("    function TagSync.writePath(", "    function TagSync.fetch("),
    slice("Moderation = { etag = nil", "-- RepoSync: one check"),
    slice("local function ownerOnly()", "function H.ban(a)"),
    "local ALIASES = " .. assert(src:match("local ALIASES = (%b{})")),
    post,
}, "\n")
if arg[2] == "--luau" then print(suite) else assert(load(suite, "=owner tools"))() end

--[====[
-- BEGIN MOCKS
local t, os = 1000000, {}
function os.time() return t end
local function time() return 100 end
local kickCount, walked, notices, saved, audited = 0, 0, {}, 0, {}
local function note(_, text) table.insert(notices, text) end
local genv, cleanups = { EclipseActive = true }, {}
local Players, people = {}, {}
local function position(x)
    return setmetatable({x = x}, {__sub = function(a,b) return {Magnitude = math.abs(a.x-b.x)} end})
end
local function player(id, name, display, x)
    local char = {}
    local root = { Position = position(x), Parent = char }
    local hum = { Health = 100, MoveToFinished = { Wait = function() return true end } }
    function hum:MoveTo(point) walked = walked + 1; root.Position = point end
    function char:FindFirstChildOfClass(_) return hum end
    function char:FindFirstChild(_) return root end
    local p = { Name = name, DisplayName = display, UserId = id, Character = char, Parent = Players }
    function p:Kick() kickCount = kickCount + 1 end
    people[#people + 1] = p
    return p
end
function Players:GetPlayerByUserId(uid)
    for _, p in ipairs(people) do if p.UserId == uid and p.Parent == self then return p end end
end
function Players:GetPlayers() return people end
function Players:GetUserIdFromNameAsync(n)
    if n == "Offline" then return 70 end
    for _,p in ipairs(people) do if p.Name == n then return p.UserId end end
    error("No account")
end
table.find = table.find or function(l, x) for i, v in ipairs(l) do if v == x then return i end end end
local owner = player(1, "Captain", "Sam", 30)
local co = player(2, "Manager", "Chris", 0)
local target = player(3, "Erin23", "Sam", 0)
local second = player(4, "Erin12", "Sam", 0)
local third = player(5, "Sam", "Erin23", 0)
local plr = owner
local SETTINGS, TAG_EDITORS = { OwnerIds = { [1] = true }, AuditViewers = {}, TagSync = { pollSeconds = 20 } }, { "manager" }
local game = { JobId = "here" }
local Enum = { PathStatus = {Success=1}, PathWaypointAction = {Jump=2} }
local pathOK = true
function game:GetService(key)
    assert(key == "PathfindingService")
    return {CreatePath=function()
        return {
            Status=pathOK and 1 or 0, ComputeAsync=function() end, Destroy=function() end,
            GetWaypoints=function()return { {}, {Position=position(26)} }end,
        }
    end}
end
local task = { spawn = function(fn, ...) fn(...) end, delay = function(_,f) return {fire=f} end, cancel = function(j) j.closed=true end }
local UIAPI, PLAYERS = {}, nil
local H, Moderation = {}, nil
local Doc, serial = {}, 0
local HttpService = {}
function HttpService:JSONEncode(items)
    serial = serial + 1
    local key = "["..serial.."]"
    Doc[key] = items
    return key
end
function HttpService:JSONDecode(key) return assert(Doc[key]) end
function HttpService:GenerateGUID() return string.format("%012x",serial + 1) end
local text, sha, readCount, failRead, race, conflict, puts
local function setList(entries)
    text = HttpService:JSONEncode(entries)
    sha = tostring(serial)
    readCount, failRead, race, conflict, puts = 0, false, false, false, 0
end
setList({})
local TagSync = { token=function() return true end, tokenRefused=function() return false end }
function TagSync.readPath(path)
    assert(path == "moderation.json")
    readCount = readCount + 1
    if failRead then return false, "offline" end
    if race and readCount == 2 then return true, text, "changed" end
    return true, text, sha
end
local function headers()return {}end
local function apiUrl(path) return path end
local function b64encode(body) return body end
local CFG = {branch="test"}
local function httpRequest(request)
    local payload = Doc[request.Body]
    assert(request.Url == "moderation.json" and request.Method == "PUT" and payload.sha == sha)
    puts = puts + 1
    if conflict then return {StatusCode=409} end
    text, sha, saved = payload.content, tostring(serial), saved+1
    return {StatusCode=200}
end
local Perf={since=function()end}
function os.clock() return t end
-- RELEASE CODE
function Moderation.auditRecord(action, uids, reason, msg)
    audited[#audited+1] = {action=action, targets=uids}
    return true
end
local function invoke(name, ...)
    return H[ALIASES[name] or name]({...})
end
local function entry(kind, id, job, at)
    return { type=kind, userId=tostring(id), jobId=job, at=at or t, id=kind..id, reason="" }
end
local function count(kind, uid, job)
    local n=0
    for _,e in ipairs(Doc[text]) do
        if e.type == kind and e.userId == tostring(uid) and e.jobId == job then n=n+1 end
    end
    return n
end

plr=target
local reads=readCount
for _,cmd in ipairs({"serverban","serverunban","unsban","unserverban","kick","bring"}) do invoke(cmd,"3") end
assert(not Moderation.bring({4}) and not Moderation.unserverBan({4}))
assert(saved==0 and readCount==reads and #audited==0)
plr=owner
for _,cmd in ipairs({"serverunban","unsban","unserverban"}) do
    setList({entry("sban",70,"here"),entry("sban",70,"here"),entry("sban",70,"there"),
        entry("ban",70,nil),entry("sban",3,"here"),entry("kick",3,"here")})
    local n=saved
    invoke(cmd,"@Offline,","70","6")
    assert(saved==n+1 and count("sban",70,"here")==0 and count("sban",70,"there")==1)
    assert(count("ban",70,nil)==1 and count("sban",3,"here")==1 and count("kick",3,"here")==1)
    assert(audited[#audited].action=="unserverban" and #audited[#audited].targets==1)
    invoke(cmd,"70")
    invoke(cmd,"3,Unknown")
    invoke(cmd,"all")
    assert(saved==n+1 and #audited==saved)
end
print("Owner gates, aliases, exact offline username, scoped unban, no-op and audit passed")
local n=saved
setList({entry("sban",3,"here")})
failRead=true; invoke("serverunban","3")
failRead=false; race=true; readCount=0; invoke("serverunban","3")
assert(puts==0 and saved==n)
race=false; conflict=true; invoke("serverunban","3")
assert(puts==1 and saved==n and #audited==n)
setList({entry("sban",3,"here"),{type="unrecognized",userId="9"}})
invoke("serverunban","3"); assert(saved==n)
setList({entry("sban",3,"here")})
game.JobId="";invoke("serverunban","3");invoke("bring","3")
assert(saved==n and puts==0)
game.JobId="here"
print("Failed reads, revision changes, conflicts, unknown rows and missing server ID passed")

assert(not Moderation.bringTargets("Erin"))
assert(not Moderation.bringTargets("@Erin23,Offline"))
assert(Moderation.bringTargets("Sam")[1]==5)
assert(#Moderation.bringTargets("others")==3)
setList({entry("ban",4,nil),entry("sban",5,"here")})
invoke("bring","1,2,3,","@Erin23,4,5")
assert(saved==n+1 and count("bring",3,"here")==1 and #audited[#audited].targets==1)
local sentEntry=Doc[text][3]
assert(sentEntry.id:match("^remote:1:%x+$") and sentEntry.reason=="bring" and audited[#audited].action=="bring")
invoke("bring","3");assert(saved==n+2,"a second bring is allowed")
invoke("remote","dance","3");invoke("remote","message","3");assert(saved==n+2,"only the listed commands")
invoke("remote","message","3","hello","there");assert(saved==n+3 and audited[#audited].action=="remote")
assert(Doc[text][#Doc[text]].reason=="message hello there")
-- on the player's side: runs by itself, once, only from an owner who is here, only in this server and in time
plr=target
local did={}
Moderation.runRemote=function(who,cmd,words) did[#did+1]=who.Name..":"..cmd..(words~="" and ":"..words or "") end
local k=0
local function send(from,job,at,line)
    k=k+1
    local v=entry("bring",3,job,at);v.id="remote:"..from..":"..string.format("%x",4096+k);v.reason=line
    setList({v});assert(Moderation.pull(true));return v
end
local v=send(1,"here",t,"bring");assert(did[1]=="Captain:bring")
setList({v});Moderation.pull(true);assert(#did==1,"once")
send(4,"here",t,"bring");send(1,"elsewhere",t,"bring");send(1,"here",t-200,"bring");send(1,"here",t-110,"bring");send(1,"here",t,"print(1)")
assert(#did==1,"not an owner, another server, too old, from before joining, not in the list")
send(2,"here",t,"message be nice");assert(did[2]=="Manager:message:be nice")
owner.Parent=nil;send(1,"here",t,"freeze");owner.Parent=Players;assert(#did==2)
local old=entry("bring",3,"here");old.id="invite:1:ff";setList({old});Moderation.pull(true);assert(#did==2,"an old invitation does nothing")
print("Remote owner commands: fixed list, owners only, once, this server only passed")
for _,kind in ipairs({"ban","sban","kick"}) do
    local b=entry("bring",3,"here");b.id="remote:1:"..kind:gsub("%W",""):byte().."a";b.reason="bring"
    setList({b,entry(kind,3,"here")});assert(Moderation.pull(true))
end
assert(kickCount==3 and #did==2,"a kick or ban goes first")
plr=owner;setList({entry("sban",1,"here")});assert(Moderation.pull(true) and kickCount==3)
genv.EclipseActive=false
for _,cb in ipairs(cleanups) do cb() end
plr=target;local after=entry("bring",3,"here");after.id="remote:1:abcd";after.reason="bring";Moderation.entries={after};Moderation.checkRemote();assert(#did==2)
print("Mandatory moderation priority, protected owners and shutdown passed")
-- END MOCKS
]====]
