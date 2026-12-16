local MOD_NAME = "WarlikeTerraprisma"
local MOD_VERSION = "0.1.0"
local RUNTIME_KEY = "__warlike_terraprisma_runtime"
-- Invalidate old callbacks before registering a new generation on hot reload.
local previous = _G[RUNTIME_KEY]
local generation_token = { hooks = {}, ready = false }
_G[RUNTIME_KEY] = generation_token

local function unregister_hooks(runtime)
    if type(runtime) ~= "table" or type(UnregisterHook) ~= "function" then
        return
    end
    for _, hook in ipairs(runtime.hooks or {}) do
        pcall(UnregisterHook, hook.path, hook.pre_id, hook.post_id)
    end
    runtime.hooks = {}
end

unregister_hooks(previous)

local function is_current_generation()
    return generation_token.ready and _G[RUNTIME_KEY] == generation_token
end

-- Retain these switches for production builds. Production packaging should
-- disable them instead of deleting the instrumentation.
local debug_enabled = false
local debug_notifications = false
local debug_console = false

local ORDER_DEFENSIVE = 0
local ORDER_AGGRESSIVE = 1
local ORDER_PEACEFUL = 2

local PATHS = {
    find_homing = "/Script/Pal.PalUtility:FindHomingTarget_ForPlayer",
    find_nearest = "/Script/Pal.PalUtility:GetNearestEnemyByLocation",
    order_feedback =
        "/Script/Pal.PalOtomoHolderComponentBase:" ..
        "NotifyOtomoOrderFeedback_ToAll",
    direct_feedback =
        "/Script/Pal.PalOtomoHolderComponentBase:" ..
        "NotifyDirectOrderTargetFeedback_ToAll",
    dead_feedback =
        "/Script/Pal.PalDamageReactionComponent:CallDeadDelegate_ToALL",
}

local ASSETS = {
    "/Game/Pal/Blueprint/Weapon/Other/BP_YakushimaBlade003_Blade",
    "/Game/Pal/Blueprint/Weapon/Other/BP_DroneLauncher_Drone",
}

local BLADE_CLASSES = {
    "BP_YakushimaBlade003_Blade_C",
    "BP_DroneLauncher_Drone_C",
}

local counters = {
    homing_seen = 0,
    homing_matched = 0,
    nearest_seen = 0,
    nearest_matched = 0,
    aggressive_options = 0,
    peaceful_options = 0,
    direct_overrides = 0,
    command_refreshes = 0,
    corpse_targets_cleared = 0,
    failures = 0,
}

local cached_utility = nil
local holder_by_player = {}
local state_by_player = {}
local first_search_match_reported = false
local first_search_miss_reported = false

local function unwrap(value)
    if value == nil then
        return nil
    end
    local ok, result = pcall(function()
        return value:get()
    end)
    if ok then
        return result
    end
    return value
end

local function is_valid(object)
    object = unwrap(object)
    if object == nil then
        return false
    end
    local ok, valid = pcall(function()
        return object:IsValid()
    end)
    return ok and valid == true
end

local function full_name(object)
    object = unwrap(object)
    if not is_valid(object) then
        return "<invalid>"
    end
    local ok, value = pcall(function()
        return object:GetFullName()
    end)
    return ok and tostring(value) or tostring(object)
end

local function same_object(left, right)
    left = unwrap(left)
    right = unwrap(right)
    if not is_valid(left) or not is_valid(right) then
        return false
    end
    if left == right then
        return true
    end
    return full_name(left) == full_name(right)
end

local function console_log(level, event, message)
    if not debug_enabled or not debug_console then
        return
    end
    print(string.format(
        "[%s %s] %s %s: %s\n",
        MOD_NAME,
        MOD_VERSION,
        level,
        event,
        tostring(message or "")
    ))
end

local function notify(message)
    if not debug_enabled or not debug_notifications then
        return
    end
    pcall(function()
        local manager = FindFirstOf("PalLogManager")
        if is_valid(manager) then
            manager:AddLog(1, FText("[Warlike Terraprisma] " .. message), {})
        end
    end)
end

local function report_failure(event, value)
    counters.failures = counters.failures + 1
    console_log("ERROR", event, value)
end

local function number_value(value)
    value = unwrap(value)
    if type(value) == "number" then
        return value
    end
    return tonumber(value)
end

local function bool_field(struct_value, name)
    local ok, value = pcall(function()
        return unwrap(struct_value[name])
    end)
    return ok and (value == true or tonumber(value) == 1)
end

local function number_field(struct_value, name)
    local ok, value = pcall(function()
        return number_value(struct_value[name])
    end)
    return ok and value or nil
end

local function set_field(struct_value, name, value)
    local ok, error_value = pcall(function()
        struct_value[name] = value
    end)
    if not ok then
        report_failure("set_search_option", name .. "=" .. tostring(error_value))
    end
    return ok
end

local function get_utility()
    if is_valid(cached_utility) then
        return cached_utility
    end
    local ok, utility = pcall(
        StaticFindObject,
        "/Script/Pal.Default__PalUtility"
    )
    if ok and is_valid(utility) then
        cached_utility = utility
        return utility
    end
    return nil
end

local function is_dead_target(target)
    target = unwrap(target)
    if not is_valid(target) then
        return true
    end
    local utility = get_utility()
    if not is_valid(utility) then
        return false
    end
    local ok, dead = pcall(function()
        return utility:IsDead(target)
    end)
    return ok and dead == true
end

local function is_live_target(target)
    return is_valid(target) and not is_dead_target(target)
end

local function get_holder(player)
    player = unwrap(player)
    if not is_valid(player) then
        return nil
    end
    local player_key = full_name(player)
    local cached_holder = holder_by_player[player_key]
    if is_valid(cached_holder) then
        return cached_holder
    end
    local utility = get_utility()
    if not is_valid(utility) then
        return nil
    end
    local ok, holder = pcall(function()
        return utility:GetOtomoHolderComponent(player)
    end)
    if ok and is_valid(holder) then
        holder_by_player[player_key] = holder
        return holder
    end
    return nil
end

local function decode_order(value)
    value = unwrap(value)
    local numeric = tonumber(value)
    if numeric ~= nil then
        return numeric
    end
    local text = tostring(value)
    if string.find(text, "Warlike", 1, true) then
        return ORDER_AGGRESSIVE
    end
    if string.find(text, "NotCombat", 1, true) then
        return ORDER_PEACEFUL
    end
    if string.find(text, "Default", 1, true) then
        return ORDER_DEFENSIVE
    end
    return nil
end

local function get_order(holder)
    holder = unwrap(holder)
    if not is_valid(holder) then
        return nil
    end
    local ok, value = pcall(function()
        return holder:GetOtomoOrder()
    end)
    return ok and decode_order(value) or nil
end

local function get_direct_target(holder)
    holder = unwrap(holder)
    if not is_valid(holder) then
        return nil
    end
    local ok, target = pcall(function()
        return holder:GetDirectOrderTarget()
    end)
    target = ok and unwrap(target) or nil
    return is_live_target(target) and target or nil
end

local function holder_player(holder)
    holder = unwrap(holder)
    if not is_valid(holder) then
        return nil
    end
    local ok, player = pcall(function()
        return holder:TryGetOwnerControlledCharacter()
    end)
    player = ok and unwrap(player) or nil
    return is_valid(player) and player or nil
end

local function get_player_state(player)
    player = unwrap(player)
    if not is_valid(player) then
        return nil
    end
    local player_key = full_name(player)
    local holder = get_holder(player)
    if not is_valid(holder) then
        return nil
    end
    local state = state_by_player[player_key]
    if state == nil or not same_object(state.holder, holder) then
        state = {
            holder = holder,
            order = get_order(holder),
            direct_target = get_direct_target(holder),
        }
        state_by_player[player_key] = state
    elseif not is_live_target(state.direct_target) then
        state.direct_target = nil
    end
    return state
end

local function signature_matches(option, max_range, front_degree)
    option = unwrap(option)
    if option == nil then
        return false
    end

    -- These values are the distinctive option signature constructed by
    -- BP_YakushimaBlade003_Blade.UpdateTarget. The Drone Launcher drone
    -- inherits that function and its defaults.
    if math.abs((number_field(option, "MaxRangeCap") or -1) - 50000) > 0.5 then
        return false
    end
    if not bool_field(option, "bFilterByHateList") or
        not bool_field(option, "bCheckAimTargetSocket") or
        not bool_field(option, "bTargetNeutral") or
        not bool_field(option, "bTargetPlayer") or
        bool_field(option, "bTargetFriend") or
        bool_field(option, "bLineTrace") or
        bool_field(option, "bIgnoreRidePal") then
        return false
    end
    if max_range ~= nil and math.abs(max_range - 3000) > 0.5 then
        return false
    end
    if front_degree ~= nil and math.abs(front_degree - 180) > 0.5 then
        return false
    end
    return true
end

local function suppress_automatic_search(option, max_range_param)
    set_field(option, "bTargetFriend", false)
    set_field(option, "bTargetNeutral", false)
    set_field(option, "bTargetPlayer", false)
    set_field(option, "bFilterByHateList", true)
    set_field(option, "MaxRangeCap", 0.0)
    if max_range_param ~= nil then
        pcall(function()
            max_range_param:set(0.0)
        end)
    end
    counters.peaceful_options = counters.peaceful_options + 1
end

local function apply_search_mode(player, option_param, max_range_param)
    player = unwrap(player)
    local option = unwrap(option_param)
    local state = get_player_state(player)
    local order = state and state.order or nil
    if order == nil then
        return nil
    end

    local direct_target = state.direct_target
    if is_live_target(direct_target) then
        counters.direct_overrides = counters.direct_overrides + 1
        return direct_target
    end

    if order == ORDER_AGGRESSIVE then
        set_field(option, "bFilterByHateList", false)
        counters.aggressive_options = counters.aggressive_options + 1
    elseif order == ORDER_PEACEFUL then
        suppress_automatic_search(option, max_range_param)
    end
    -- Defensive deliberately preserves the vanilla hate-list filter.
    return nil
end

local function report_first_search(matched, function_name)
    if matched and not first_search_match_reported then
        first_search_match_reported = true
        console_log(
            "INFO",
            "targeting_signature_matched",
            function_name .. " options can now follow Pal commands"
        )
    elseif not matched and not first_search_miss_reported then
        first_search_miss_reported = true
        console_log(
            "DEBUG",
            "targeting_signature_ignored",
            function_name .. " call did not match the weapon signature"
        )
    end
end

local function on_find_homing(
    _,
    player_param,
    min_range_param,
    max_range_param,
    front_degree_param,
    option_param
)
    if not is_current_generation() then
        return nil
    end
    counters.homing_seen = counters.homing_seen + 1
    local max_range = number_value(max_range_param)
    local front_degree = number_value(front_degree_param)
    local min_range = number_value(min_range_param)
    local option = unwrap(option_param)
    local matched = max_range ~= nil and front_degree ~= nil and
        min_range ~= nil and math.abs(min_range) < 0.5 and
        signature_matches(option, max_range, front_degree)
    report_first_search(matched, "FindHomingTarget_ForPlayer")
    if not matched then
        return nil
    end
    counters.homing_matched = counters.homing_matched + 1
    return apply_search_mode(player_param, option_param, max_range_param)
end

local function on_find_nearest(
    _,
    _,
    character_param,
    _,
    option_param
)
    if not is_current_generation() then
        return nil
    end
    counters.nearest_seen = counters.nearest_seen + 1
    local option = unwrap(option_param)
    local matched = signature_matches(option, nil, nil)
    report_first_search(matched, "GetNearestEnemyByLocation")
    if not matched then
        return nil
    end
    counters.nearest_matched = counters.nearest_matched + 1
    return apply_search_mode(character_param, option_param, nil)
end

local function read_property(object, name)
    object = unwrap(object)
    if not is_valid(object) then
        return nil
    end
    local ok, value = pcall(function()
        return object:GetPropertyValue(name)
    end)
    if not ok then
        ok, value = pcall(function()
            return object[name]
        end)
    end
    value = ok and unwrap(value) or nil
    return value
end

local function write_current_target(blade, target)
    blade = unwrap(blade)
    target = unwrap(target)
    if not is_valid(blade) then
        return false
    end
    local ok = pcall(function()
        blade:SetPropertyValue("CurrentTarget", target)
    end)
    if not ok then
        ok = pcall(function()
            blade.CurrentTarget = target
        end)
    end
    return ok
end

local function for_each_blade(callback)
    local seen = {}
    for _, class_name in ipairs(BLADE_CLASSES) do
        local ok, objects = pcall(FindAllOf, class_name)
        if ok and type(objects) == "table" then
            for _, blade in ipairs(objects) do
                local key = full_name(blade)
                if not seen[key] and is_valid(blade) then
                    seen[key] = true
                    callback(blade)
                end
            end
        end
    end
end

local function clear_dead_target(dead_actor)
    dead_actor = unwrap(dead_actor)
    if not is_valid(dead_actor) then
        return
    end
    for _, state in pairs(state_by_player) do
        if same_object(state.direct_target, dead_actor) then
            state.direct_target = nil
        end
    end
    local cleared = 0
    for_each_blade(function(blade)
        local current_target = read_property(blade, "CurrentTarget")
        if same_object(current_target, dead_actor) and
            write_current_target(blade, nil) then
            cleared = cleared + 1
        end
    end)
    if cleared > 0 then
        counters.corpse_targets_cleared =
            counters.corpse_targets_cleared + cleared
        console_log(
            "INFO",
            "corpse_target_cleared",
            string.format("target=%s blades=%d", full_name(dead_actor), cleared)
        )
    end
end

local function on_dead_feedback(context)
    if not is_current_generation() then
        return
    end
    local component = unwrap(context)
    if not is_valid(component) then
        return
    end
    local ok, owner = pcall(function()
        return component:GetOwner()
    end)
    if ok then
        clear_dead_target(owner)
    end
end

local function apply_holder_state(
    holder,
    supplied_direct_target,
    direct_was_supplied,
    supplied_order
)
    holder = unwrap(holder)
    local player = holder_player(holder)
    if not is_valid(player) then
        return
    end
    local player_key = full_name(player)
    holder_by_player[player_key] = holder
    local direct_target = unwrap(supplied_direct_target)
    if not direct_was_supplied and not is_live_target(direct_target) then
        direct_target = get_direct_target(holder)
    end
    if not is_live_target(direct_target) then
        direct_target = nil
    end
    local order = supplied_order
    if order == nil then
        order = get_order(holder)
    end
    state_by_player[player_key] = {
        holder = holder,
        order = order,
        direct_target = direct_target,
    }
    local updated = 0
    for_each_blade(function(blade)
        local owner = read_property(blade, "OwnerCharacter")
        if same_object(owner, player) and
            write_current_target(blade, direct_target) then
            updated = updated + 1
        end
    end)
    counters.command_refreshes = counters.command_refreshes + 1
    console_log(
        "INFO",
        "command_refresh",
        string.format(
            "player=%s direct=%s blades=%d mode=%s",
            full_name(player),
            full_name(direct_target),
            updated,
            tostring(order)
        )
    )
end

local function on_order_feedback(context, order_param)
    if not is_current_generation() then
        return
    end
    local holder = unwrap(context)
    local order = decode_order(order_param)
    -- Clear a stale target on every mode transition. If a direct target is
    -- active it is restored, preserving the direct-command override.
    apply_holder_state(holder, get_direct_target(holder), false, order)
    if order == ORDER_AGGRESSIVE then
        notify("Aggressive targeting enabled")
    elseif order == ORDER_PEACEFUL then
        notify("Automatic targeting disabled")
    elseif order == ORDER_DEFENSIVE then
        notify("Defensive targeting enabled")
    end
end

local function on_direct_feedback(context, target_param)
    if not is_current_generation() then
        return
    end
    apply_holder_state(unwrap(context), unwrap(target_param), true, nil)
end

local function register_native_hook(name, path, pre_callback)
    local ok, pre_id, post_id = pcall(RegisterHook, path, pre_callback)
    if ok and type(pre_id) == "number" and type(post_id) == "number" then
        table.insert(generation_token.hooks, {
            path = path, pre_id = pre_id, post_id = post_id,
        })
    else
        ok = false
    end
    console_log(
        ok and "INFO" or "ERROR",
        "hook_registration",
        string.format(
            "name=%s path=%s pre=%s post=%s error=%s",
            name,
            path,
            tostring(pre_id or ""),
            tostring(post_id or ""),
            ok and "" or tostring(pre_id)
        )
    )
    return ok
end

local function refresh_existing_blades()
    if not is_current_generation() then return end
    for_each_blade(function(blade)
        local player = read_property(blade, "OwnerCharacter")
        local state = get_player_state(player)
        local order = state and state.order or nil
        local direct_target = state and state.direct_target or nil
        if is_live_target(direct_target) then
            write_current_target(blade, direct_target)
        elseif order == ORDER_PEACEFUL then
            write_current_target(blade, nil)
        end
    end)
end

for _, asset_path in ipairs(ASSETS) do
    pcall(function()
        LoadAsset(asset_path)
    end)
end

local required_hooks = {
    register_native_hook(
        "find_homing",
        PATHS.find_homing,
        on_find_homing
    ),
    register_native_hook(
        "find_nearest",
        PATHS.find_nearest,
        on_find_nearest
    ),
    register_native_hook(
        "order_feedback",
        PATHS.order_feedback,
        on_order_feedback
    ),
    register_native_hook(
        "direct_feedback",
        PATHS.direct_feedback,
        on_direct_feedback
    ),
    register_native_hook(
        "dead_feedback",
        PATHS.dead_feedback,
        on_dead_feedback
    ),
}

local all_hooks_ready = true
for _, ready in ipairs(required_hooks) do
    all_hooks_ready = all_hooks_ready and ready
end

if all_hooks_ready then
    generation_token.ready = true
    -- A queued callback may outlive its Lua generation. Check on execution.
    if type(ExecuteInGameThreadWithDelay) == "function" then
        ExecuteInGameThreadWithDelay(1000, refresh_existing_blades)
    else
        ExecuteInGameThread(refresh_existing_blades)
    end
    local load_action = "loaded (pre-hook-only search build)"
    console_log(
        "INFO",
        "initialized",
        string.format(
            "%s %s; five reflected hooks registered; " ..
            "no Tick or recurring scan added",
            MOD_VERSION,
            load_action
        )
    )
    notify(MOD_VERSION .. " " .. load_action)
else
    unregister_hooks(generation_token)
    report_failure(
        "initialization_incomplete",
        "one or more required hooks failed; behavior remains fail-closed"
    )
end
