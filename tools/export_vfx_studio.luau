-- Run in Studio's edit-mode Command Bar. Select one Model or BasePart.
local SerializationService = game:GetService("SerializationService")
local Selection = game:GetService("Selection")
local selected = Selection:Get()
assert(#selected == 1, "Select a single VFX Model or BasePart. Group multiple roots first.")
local root = selected[1]
assert(root:IsA("Model") or root:IsA("BasePart"), "Select a Model or BasePart")
assert(root.Archivable, "Enable Archivable for the selected VFX")
for _, child in ipairs(root:GetDescendants()) do
    assert(not child:IsA("LuaSourceContainer"), "Remove scripts from the VFX before export")
end
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function encodeBase64(data: string): string
    local out = table.create(math.ceil(#data / 3) * 4)
    local idx = 1
    for i = 1, #data, 3 do
        local a, b, c = string.byte(data, i, i + 2)
        local n = bit32.bor(bit32.lshift(a, 16), bit32.lshift(b or 0, 8), c or 0)
        for j = 0, 3 do
            local k = bit32.extract(n, 18 - j * 6, 6) + 1
            out[idx] = (j < 2 or i + j - 1 <= #data) and B64:sub(k, k) or "="
            idx += 1
        end
    end
    return table.concat(out)
end
local serializedBuffer = SerializationService:SerializeInstancesAsync(selected)
local base64String = encodeBase64(buffer.tostring(serializedBuffer))
-- Keep a complete copy even if Studio truncates Output.
local result = Instance.new("StringValue")
result.Name = root.Name .. "_VFX_Base64"
result.Value = base64String
result.Parent = game:GetService("ServerStorage")
Selection:Set({result})
print("=== COPY STRING BELOW (also saved to the selected StringValue) ===")
print(base64String)
