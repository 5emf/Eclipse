local s=assert(io.open("Eclipse.lua")):read("a")
local obj,files={},{}
local function tuple(...)return {...}end
local e=setmetatable({Aura={},Vector2={new=tuple},Vector3={new=tuple},Color3={fromRGB=tuple},
    UDim2={fromScale=tuple},fxNew=function(class,p,parent)
        p.class=class
        p.Destroy=function(self)self.dead=true end
        obj[#obj+1]=p
        return p
    end},{__index=_G})
assert(load(s:sub(s:find("Aura.exclusive =",1,true),s:find('Aura.register("the_strongest"',1,true)-1),"sheets","t",e))()
local board,step=e.Aura.flipbook({},"rose",9.8,.55,-1.45)
assert(#obj==4 and not step(.3) and obj[3].Rotation and not board.AlwaysOnTop)
local writes=0
function e.writefile(path,png) files[path]=png;writes=writes+1 end
function e.getcustomasset(path)return path end
for _,id in ipairs({"red","blue","violet","rose"}) do
    obj={}
    local emitter={Enabled=true,clears=0,Clear=function(self) self.clears=self.clears+1 end}
    local beam={Enabled=true}
    local gui,advance=e.Aura.flipbook({},id,4,0,0,e.Aura.nativeLayers({emitter},{beam}))
    local image=obj[2]
    local file=assert(io.open("assets/exclusive/"..id..".png","rb"))
    assert(files[image.Image]==file:read("a"))
    file:close()
    assert(not advance(0) and emitter.Enabled and beam.Enabled and image.ImageTransparency==0)
    image.IsLoaded=true
    local cell=image.ImageRectSize[1]
    for i=0,31 do
        assert(advance(i/16,1))
        assert(image.ImageRectOffset[1]==i%4*cell and image.ImageRectOffset[2]==math.floor(i%16/4)*cell)
    end
    advance(.2,0)
    assert(not gui.Enabled and not obj[3].Visible and not emitter.Enabled and not beam.Enabled)
    assert(emitter.clears==1)
    image.IsLoaded=false
    assert(not advance(.3,1) and image.ImageTransparency==0 and obj[3].Visible and emitter.Enabled and beam.Enabled)
    image.IsLoaded=true
    assert(advance(.4,1) and not obj[3].Visible and emitter.clears==2 and image.ImageTransparency==0)
    e.Aura.flipbook({},id,4,0,0)
end
assert(writes==4)
print("Four embedded PNGs byte-verified, all frame offsets, fallback, load transition, caching and hide passed")

-- A render-driven client never starts a fully transparent request.
local function reset()
    obj={}
    assert(load(s:sub(s:find("Aura.exclusive =",1,true),s:find('Aura.register("the_strongest"',1,true)-1),"sheets","t",e))()
end
reset()
local t=0
e.os={clock=function()return t end}
e.isfile=function()return true end
e.readfile=function(path)return files[path]:sub(1,-2).."!" end
local count=0
e.getcustomasset=function(path)
    count=count+1
    if count==1 then error("busy") end
    return path
end
local _,tick=e.Aura.flipbook({},"red",4,0,0)
assert(not tick(0) and writes==5)
t=2
assert(not tick(.1) and count==2 and writes==6)
local label=obj[#obj]
assert(label.ImageRectSize and label.ImageTransparency==0)
label.IsLoaded=label.ImageTransparency<1
assert(tick(.2) and not obj[2].Visible)
reset()
local defer
e.task={defer=function(f)defer=f end}
e.Enum={AssetFetchStatus={Success="success"}}
e.game={GetService=function()return {PreloadAsync=function(_,images,cb)
    assert(images[1].ImageTransparency==0)
    cb("uri","success")
end}end}
local _,show=e.Aura.flipbook({},"violet",4,0,0)
obj[2].Parent=obj[1]
assert(not show(0,0))
defer()
assert(show(.5,1) and obj[2].ImageTransparency==0 and not obj[3].Visible)
print("Visibility-driven load, damaged cache, registration retry and preload passed")
