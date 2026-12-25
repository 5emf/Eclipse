-- lua5.4 tools/test_cmdbar.lua Eclipse.lua : the command bar never fills anything in while you type
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
-- build 328 (owner: "remove command autofill when space is pressed"): typing never changes the text, only the grey suggestion
local a = assert(src:find('cmdInput:GetPropertyChangedSignal("Text"):Connect(function()', 1, true))
local b = assert(src:find("cmdInput.FocusLost:Connect", a, true))
if src:sub(a, b):find("cmdInput.Text =", 1, true) or src:find("typedSpace", 1, true) then fails = fails + 1; print("FAIL a typed space still fills something in") end
if not src:sub(a, b):find("suggestionLabel.Text = txt .. doc", 1, true) then fails = fails + 1; print("FAIL the grey suggestion is gone") end
-- peer auras: an unknown aura makes the receiver load the aura library and learn again
assert(src:find("if L and L.load and #L.models == 0 and not L.loading and now - libraryTry > LIBRARY_RETRY then", 1, true), "no library load on unknown auras")
-- the rarity command wears through the aura system (so it is sent to other users)
assert(src:find('if L and L.wearSelf and Aura.defs[rid] then', 1, true), "rarity command is local only")
-- the MENU button on the command bar is always there (build 217: it was hidden in the standard style / on alts)
assert(src:find("    menuBtn.Visible = true", 1, true), "MENU button not shown at start")
assert(not src:find("menuBtn.Visible = false", 1, true), "something still hides the MENU button")
print(fails == 0 and "ALL OK" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
