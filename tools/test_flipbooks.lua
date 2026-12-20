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
    local gui,advance=e.Aura.flipbook({},id,4,0,0)
    local image=obj[2]
    local file=assert(io.open("assets/exclusive/"..id..".png","rb"))
    assert(files[image.Image]==file:read("a"))
    file:close()
    assert(not advance(0) and not obj[3].dead)
    image.IsLoaded=true
    local cell=image.ImageRectSize[1]
    for i=0,31 do
        assert(advance(i/16,1))
        assert(image.ImageRectOffset[1]==i%4*cell and image.ImageRectOffset[2]==math.floor(i%16/4)*cell)
    end
    advance(.2,0)
    assert(not gui.Enabled and obj[3].dead)
    e.Aura.flipbook({},id,4,0,0)
end
assert(writes==4)
print("Four embedded PNGs byte-verified, all frame offsets, fallback, load transition, caching and hide passed")
