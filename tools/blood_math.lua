-- Offline CFrame and Vector3 subset used for checking the production rig.
math.clamp=function(v,l,h)return math.min(math.max(v,l),h)end
math.atan2=math.atan
local V,C={},{}
local function v(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V)end
function V.__index(p,k)
 if k=="Magnitude" then return math.sqrt(p.X*p.X+p.Y*p.Y+p.Z*p.Z) end
 if k=="Unit" then return p*(1/p.Magnitude) end
 return V[k]
end
function V.__add(a,b)return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
function V.__sub(a,b)return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
function V.__mul(a,b)if type(b)=="number" then return v(a.X*b,a.Y*b,a.Z*b)end;return v(a.X*b.X,a.Y*b.Y,a.Z*b.Z)end
function V:Cross(b)return v(self.Y*b.Z-self.Z*b.Y,self.Z*b.X-self.X*b.Z,self.X*b.Y-self.Y*b.X)end
function V:Dot(b)return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
function V:Lerp(b,t)return self+(b-self)*t end
Vector3={new=v}
local function mat(p,x,y,z)return setmetatable({Position=p,RightVector=x,UpVector=y,Back=z},C)end
local function new(x,y,z)return mat(type(x)=="table" and x or v(x,y,z),v(1),v(0,1),v(0,0,1))end
local function rotate(m,b)
 local x,y,z=m.RightVector,m.UpVector,m.Back
 return v(x.X*b.X+y.X*b.Y+z.X*b.Z,x.Y*b.X+y.Y*b.Y+z.Y*b.Z,x.Z*b.X+y.Z*b.Y+z.Z*b.Z)
end
C.__index=C
function C.__mul(a,b)
 if b.Position then return mat(a*b.Position,rotate(a,b.RightVector),rotate(a,b.UpVector),rotate(a,b.Back))end
 return a.Position+rotate(a,b)
end
C.PointToWorldSpace=C.__mul
local function angles(x,y,z)
 local a,b,c,d,e,f=math.cos(x),math.sin(x),math.cos(y),math.sin(y),math.cos(z),math.sin(z)
 return mat(v(),v(c*e,a*f+b*d*e,b*f-a*d*e),v(-c*f,a*e-b*d*f,b*e+a*d*f),v(d,-b*c,a*c))
end
CFrame={new=new,Angles=angles,fromMatrix=mat,lookAt=function(p,q)
 local z=(p-q).Unit
 local x=v(0,1):Cross(z).Unit
 return mat(p,x,z:Cross(x),z)
end}
function V.__div(p,x)return p*(1/x)end
function V:Min(b)return v(math.min(self.X,b.X),math.min(self.Y,b.Y),math.min(self.Z,b.Z))end
function V:Max(b)return v(math.max(self.X,b.X),math.max(self.Y,b.Y),math.max(self.Z,b.Z))end
function C:ToObjectSpace(b)
 local x,y,z=self.RightVector,self.UpVector,self.Back
 local inv=mat(v(),v(x.X,y.X,z.X),v(x.Y,y.Y,z.Y),v(x.Z,y.Z,z.Z))
 inv.Position=rotate(inv,self.Position)*-1
 return inv*b
end
C.__index=function(m,k)if k=='Rotation' then return mat(v(),m.RightVector,m.UpVector,m.Back)end;return C[k]end
