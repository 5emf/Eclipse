-- lua5.4 tools/test_cmdbar.lua Eclipse.lua : the command bar fills in a command only on a typed space
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local a = assert(src:find("--// TYPEDSPACE-BEGIN", 1, true))
local b = assert(src:find("--// TYPEDSPACE-END", a, true))
local UIAPI = {}
assert(load(src:sub(a, b - 1), "typedSpace", "t", { UIAPI = UIAPI }))()
local f, fails = UIAPI.typedSpace, 0
local function check(prev, txt, want)
    local got = f(prev, txt)
    if got ~= want then fails = fails + 1; print(("FAIL %q -> %q: %s"):format(prev, txt, tostring(got))) end
end
check("fl", "fl ", true)          -- typed a space after a partial command: fill in
check("fly bob", "fly bob ", true) -- after a player name
check("fly ", "fly", false)        -- backspace
check("fly b", "fly ", false)      -- deleting back to a trailing space must not fill in
check("flyy ", "fly ", false)      -- deleting inside the word
check("", "fl ", false)            -- pasted
check("fl", "f l", false)          -- space typed in the middle
check(nil, " ", true)
-- the handler uses it and remembers the text it set itself
assert(src:find("local spaceHit = UIAPI.typedSpace(prevText, txt)", 1, true), "handler does not use typedSpace")
assert(select(2, src:gsub("lastText = cmdInput.Text", "")) >= 2, "fills do not update lastText")
-- peer auras: an unknown aura makes the receiver load the aura library and learn again
assert(src:find("if L and L.load and #L.models == 0 and not L.loading and now - libraryTry > LIBRARY_RETRY then", 1, true), "no library load on unknown auras")
-- the rarity command wears through the aura system (so it is sent to other users)
assert(src:find('if L and L.wearSelf and Aura.defs[rid] then', 1, true), "rarity command is local only")
-- the MENU button on the command bar is always there (build 217: it was hidden in the standard style / on alts)
assert(src:find("    menuBtn.Visible = true", 1, true), "MENU button not shown at start")
assert(not src:find("menuBtn.Visible = false", 1, true), "something still hides the MENU button")
print(fails == 0 and "ALL OK" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
