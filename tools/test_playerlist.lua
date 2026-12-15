-- lua5.4 tools/test_playerlist.lua Eclipse.lua : leaderboard options (friend / block, scrolling, friend icon; Report removed in build 226)
-- and the Credits window's room for card outlines (build 218)
local src = assert(io.open(arg[1] or "Eclipse.lua", "rb")):read("a")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL " .. m) end end
local a = assert(src:find("-- PLAYER LIST: replaces Roblox's list", 1, true))
local b = assert(src:find('function H.players()', a, true))
local pl = src:sub(a, b)
ok(pl:find('make("ScrollingFrame", { Name = "Options"', 1, true), "a player's options sit in a scrolling frame")
ok(pl:find("Size = UDim2.new(1, -12, 0, PL.OPTIONS_H)", 1, true) and pl:find("PL.OPTIONS_H = 61", 1, true), "two rows show, the rest scroll")
ok(pl:find("CellSize = UDim2.new(1 / 3, -5, 0, 28)", 1, true), "three options a row, sized to the row")
for _, w in ipairs({ '"Unfriend" or "Friend"', '{ "Block", function() PL.prompt("block", p) end }' }) do
    ok(pl:find(w, 1, true), "option " .. w)
end
ok(pl:find('"PromptSendFriendRequest"', 1, true) and pl:find('"PromptUnfriend"', 1, true) and pl:find('"PromptBlockPlayer"', 1, true),
    "Roblox's own prompts")
ok(pl:find("if p ~= plr then", 1, true), "no friend / block on yourself")
ok(not pl:find('{ "Report", function()', 1, true), "no Report button (build 226)")
ok(pl:find('Name = "FriendIcon"', 1, true) and pl:find("plr:IsFriendsWith(p.UserId)", 1, true), "friend icon from IsFriendsWith")
ok(pl:find("tostring(friend) }", 1, true), "a row is rebuilt when friendship changes")
-- credits
ok(src:find("C.EDGE = 6", 1, true), "credits edge room")
ok(src:find('Position = UDim2.fromOffset(C.PAD - M, C.TOP - M)', 1, true) and src:find("CanvasSize = UDim2.fromOffset(0, lay.body + 2 * M)", 1, true),
    "credits scroll area reaches past the cards so outlines are not clipped")
ok(src:find("Position = UDim2.fromOffset(M + it.x - col * shrink, M + it.y)", 1, true), "cards placed inside the room")
print(fails == 0 and "ALL OK" or (fails .. " failed")); os.exit(fails == 0 and 0 or 1)
