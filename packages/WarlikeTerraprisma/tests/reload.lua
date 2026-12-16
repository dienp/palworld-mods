-- Run from the repository root with Lua 5.4. No Palworld process required.
local entry = "packages/WarlikeTerraprisma/package/WarlikeTerraprisma/Scripts/main.lua"
local active, delayed, next_id = {}, {}, 0
local fail_path
function RegisterHook(path, callback)
    local name = path:match(":(.+)$")
    if name == fail_path then error("unavailable hook") end
    assert(not active[name], "duplicate hook")
    next_id = next_id + 2
    active[name] = { handler = callback, id = next_id }
    return next_id, next_id + 1
end
function UnregisterHook(path, pre, post)
    local name = path:match(":(.+)$")
    assert(active[name].id == pre and post == pre + 1)
    active[name] = nil
end
function ExecuteInGameThreadWithDelay(ms, cb)
    assert(ms == 1000)
    table.insert(delayed, cb)
end
function LoadAsset() end
function FindFirstOf() end
local function object(name)
    return {
        IsValid = function() return true end,
        GetFullName = function() return name end,
        GetPropertyValue = function(self, key) return self[key] end,
        SetPropertyValue = function(self, key, value) self[key] = value end,
    }
end
local player, target = object("player"), object("target")
local holder, utility = object("holder"), object("utility")
function StaticFindObject() return utility end
function utility:GetOtomoHolderComponent() return holder end
function utility:IsDead(obj) return obj.dead == true end
function holder:TryGetOwnerControlledCharacter() return player end
function holder:GetOtomoOrder() return 0 end
function holder:GetDirectOrderTarget() return nil end
local blade, drone, other = object("blade"), object("drone"), object("other")
blade.OwnerCharacter, drone.OwnerCharacter = player, player
other.OwnerCharacter, other.CurrentTarget = object("different player"), target
local scans = 0
function FindAllOf(class)
    scans = scans + 1
    if class == "BP_DroneLauncher_Drone_C" then return {drone} end
    return {blade, drone, other}
end
local function options()
    return { bCheckAimTargetSocket=true, bTargetNeutral=true, bTargetPlayer=true,
        bTargetFriend=false, bLineTrace=false, bIgnoreRidePal=false,
        bFilterByHateList=true, MaxRangeCap=50000 }
end
local function count()
    local n=0
    for _ in pairs(active) do n=n+1 end
    return n
end
local function callback(name) return assert(active[name], name).handler end
dofile(entry)
assert(count() == 5)
local stale = callback("NotifyOtomoOrderFeedback_ToAll")
dofile(entry)
assert(count() == 5)
stale(holder, 1)
delayed[1]()
assert(scans == 0, "stale generation acted")
delayed[2]()
assert(scans == 2)
local order = callback("NotifyOtomoOrderFeedback_ToAll")
local search = callback("FindHomingTarget_ForPlayer")
local nearest = callback("GetNearestEnemyByLocation")
local direct = callback("NotifyDirectOrderTargetFeedback_ToAll")
local opt = options()
search(nil, player, 0, 3000, 180, opt)
assert(opt.bFilterByHateList)
order(holder, 1)
search(nil, player, 0, 2000, 180, opt)
assert(opt.bFilterByHateList, "unexpected search changed")
search(nil, player, 0, 3000, 180, opt)
assert(not opt.bFilterByHateList)
order(holder, 2)
opt = options()
nearest(nil, nil, player, nil, opt)
assert(opt.MaxRangeCap == 0 and not opt.bTargetNeutral and not opt.bTargetPlayer)
direct(holder, target)
assert(blade.CurrentTarget == target and drone.CurrentTarget == target)
assert(search(nil, player, 0, 3000, 180, options()) == target)
direct(holder, nil)
assert(not blade.CurrentTarget and not drone.CurrentTarget and other.CurrentTarget == target)
direct(holder, target)
local damage = object("damage")
function damage:GetOwner() return target end
callback("CallDeadDelegate_ToALL")(damage)
assert(not blade.CurrentTarget and not drone.CurrentTarget)
fail_path = "NotifyDirectOrderTargetFeedback_ToAll"
dofile(entry)
assert(count() == 0, "partial installation left active hooks")
fail_path = nil
dofile(entry)
assert(count() == 5)
print("Combat Targeting reload tests passed")
