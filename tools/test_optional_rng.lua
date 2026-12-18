local src = assert(io.open("Eclipse.lua")):read("a")
local code=src:sub(assert(src:find("    function G.pool()",1,true)),assert(src:find("    function G.data()",1,true))-1)
local G={rules={}}
local L={models={{id="sonar_star",odds=14000},{id="apostolos",odds=25}},rolled=function(id)return id=="fire"end}
local AuraSync={ownerOnly=function(id)return id=="apostolos"end}
assert(load("local G,L,AuraSync=...\n"..code))(G,L,AuraSync)
assert(#G.pool()==1 and #G.collection==2)
G.list=nil
G.rules={sonar_star={enabled=false},vfx_mike_solar={enabled=true,odds=34},apostolos={enabled=true},other={enabled=true}}
local pool=G.pool()
assert(#pool==1 and pool[1].id=="vfx_mike_solar" and pool[1].rarity==34)
print("PASS models, opt-in packs, ownership, restrictions")
