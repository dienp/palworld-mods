-- Visible Fishing Salvage Spots • Palworld 1.1 • UE4SS 4
local debug_enabled, debug_notifications, debug_console = false, false, false
local tag = "[VisibleFishingSalvageSpots] "
local generation = {}
_G.__visible_fishing_salvage_preview = generation
local function current() return _G.__visible_fishing_salvage_preview == generation end
local function log(s)
    if debug_enabled and debug_console then print(tag .. s .. "\n") end
end
local function valid(o) return o and o:IsValid() end
local function notice(s)
    log(s)
    if debug_notifications then
        pcall(function()
            local m = FindFirstOf("PalLogManager")
            if valid(m) then m:AddLog(1, FText("Salvage  |  " .. s), {}) end
        end)
    end
end

-- IDs 2 through 4 were retired. Keep saved IDs independent of panel order.
local pink="/Game/Pal/Effect/Common/Dungeon_Gate/NS_Dungeon_Gate_In_WorldTree"
local cyan="/Game/Pal/Effect/Common/Dungeon_Gate/NS_Dungeon_Gate_In"
local stars="/Game/Pal/Model/Prop/Architecture/PalFourDimensionalBox/NS_PalFourDimensionalBox"
local looks = {
    {id=1,name="Bloom"},
    {id=5,name="Tide",layers={{path=cyan,width=1,height=1.5}}},
    {id=6,name="Twins",layers={{path=pink,width=.24,height=1.2,x=-50},
        {path=cyan,width=.24,height=1.9,x=50}}},
    {id=7,name="Halo",layers={{path=pink,width=.87,height=.5},
        {path=cyan,width=.33,height=1.9}}},
    {id=8,name="Beam",layers={{path=pink,width=.35,height=1.65},
        {path=stars,width=1.3,height=2.5}}},
}
local function indexOf(id)
    if id==2 or id==3 or id==4 then return 1 end
    for i,look in ipairs(looks) do if look.id==id then return i end end
end
local folder = os.getenv("LOCALAPPDATA")
local path = folder and folder .. "\\VisibleFishingSalvageSpots.ini"
local function readPrefs(file)
    if not file then return end
    local f = io.open(file,"r")
    if not f then return end
    local text = f:read(256) or ""
    f:close()
    -- Ignore the retired chest brightness field in older settings.
    text=text:gsub("%s+brightness=%d+%s+"," ")
    local e,l,s = text:match("^enabled=([01])%s+look=(%d+)%s+size=(%d+)%s*$")
    l,s = indexOf(tonumber(l)),tonumber(s)
    if not e or not looks[l] or s < 25 or s > 200 then return end
    return {enabled=e=="1",look=l,size=s}
end
local prefs = readPrefs(path) or (path and readPrefs(path..".bak")) or {enabled=true,look=1,size=100}
local saveFailed = false
local function savePrefs()
    if not path then return false end
    local tmp, bak = path..".tmp", path..".bak"
    local f = io.open(tmp,"w")
    if not f then return false end
    local result = f:write(string.format("enabled=%d\nlook=%d\nsize=%d\n",
        prefs.enabled and 1 or 0,looks[prefs.look].id,prefs.size))
    if not f:close() or not result or not readPrefs(tmp) then return false end
    local old = io.open(path,"r")
    if not old then return os.rename(tmp,path) end
    old:close()
    os.remove(bak)
    if not os.rename(path,bak) then return false end
    if os.rename(tmp,path) then return true end
    os.rename(bak,path)
    return false
end

local prefix = "BP_MapObject_TreasureBox_FishingJunkSpot_Junk_Rank"
local function component(spot, name)
    local c = spot:GetPropertyValue(name)
    if valid(c) then return c end
end
local function effect(c, show, size, height)
    height=height or size
    if not valid(c) then return false end
    if c.bVisible ~= show then c:SetVisibility(show,false) end
    local v = c.RelativeScale3D
    if math.abs(v.X-size) > .001 or math.abs(v.Y-size) > .001 or math.abs(v.Z-height) > .001 then
        c:SetRelativeScale3D({X=size,Y=size,Z=height})
    end
    return c.bVisible == show and math.abs(c.RelativeScale3D.X-size) < .001
end
-- Only manage our tagged children. Palworld adds its own components here too.
local tags={FName("VFSS.Marker"),FName("VFSS.Secondary")}
local function findMarker(gate,index)
    if not valid(gate) then return end
    for i=gate.AttachChildren:GetArrayNum()-1,0,-1 do
        local c=gate:GetChildComponent(i)
        if valid(c) and c:ComponentHasTag(tags[index]) then return c end
    end
end
local function removeMarker(c)
    c:SetVisibility(false,false)
    c:K2_DestroyComponent(c:GetOwner())
end
local function assetName(layer)
    return layer.path.."."..layer.path:match("[^/]+$")
end
local function resolve(look)
    local systems={}
    for i,layer in ipairs(look.layers) do
        local name=assetName(layer)
        local sys=StaticFindObject(name)
        if not valid(sys) then sys=LoadAsset(name) end
        if not valid(sys) or sys:GetFullName()~="NiagaraSystem "..name then
            error("Unavailable marker "..name)
        end
        systems[i]=sys
    end
    return systems
end
local function matches(c,layer,size)
    return valid(c.Asset) and c.Asset:GetFullName()=="NiagaraSystem "..assetName(layer)
       and math.abs(c.RelativeLocation.X-(layer.x or 0)*size)<.01
end
local function attach(gate,index,layer,sys,size)
    local c=findMarker(gate,index)
    if c and (not sys or not matches(c,layer,size)) then
        removeMarker(c)
        c=nil
    end
    if not sys then return true end
    if not c then
        local lib=StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary")
        c=lib:SpawnSystemAttached(sys,gate,FName("None"),{X=(layer.x or 0)*size,Y=0,Z=0},
            {Pitch=0,Yaw=0,Roll=0},0,true,true,0,false)
        if not valid(c) then return false end
        c.ComponentTags={tags[index]}
        if not c:ComponentHasTag(tags[index]) then removeMarker(c);return false end
    end
    return effect(c,true,size*layer.width,size*layer.height)
end
local function applySpot(spot,systems)
    if not valid(spot) or spot:GetFullName():find("Default__",1,true) then return end
    local mesh = component(spot,"StaticMesh")
    if not mesh then return end
    local gate = component(spot,"NS_SingleStar") or component(spot,"NS_Dungeon_Gate_In_WorldTree")
    local bubble = component(spot,"Niagara")
    local look, on = looks[prefs.look], prefs.enabled
    local size = on and prefs.size/100 or 1
    if not gate then return false end
    local custom=on and look.layers~=nil
    local fallback=custom and not systems
    local gateOK = effect(gate,on and not custom,custom and 1 or size)
    for i=1,#tags do
        local layer=custom and look.layers[i] or nil
        local ok,done=pcall(attach,gate,i,layer,systems and systems[i],size)
        if not ok then log("Attachment failed "..tostring(done)) end
        if not ok or not done then fallback=true end
    end
    if fallback then
        for i=1,#tags do
            local c=findMarker(gate,i)
            if c then removeMarker(c) end
        end
        effect(gate,on,size)
    end
    local bubbleOK = effect(bubble,not on,1)
    -- Neutralize the material boost baked into the legacy pak.
    mesh:SetScalarParameterValueOnMaterials(FName("Base Color Intensity"),1)
    mesh:SetScalarParameterValueOnMaterials(FName("Base Emissive Intensity"),0)
    return gateOK and bubbleOK and not fallback
end

local panel
local loaded, failed = 0,0
-- During playtesting, compare the actual components after the last edit settles.
local revision=0
local function checkFX(c, expected, size, height)
    height=height or size
    if not valid(c) then return false, "missing" end
    local v=c.RelativeScale3D
    local ok=c.bVisible==expected and math.abs(v.X-size)<.001 and
        math.abs(v.Y-size)<.001 and math.abs(v.Z-height)<.001
    return ok,string.format("visible=%s expected=%s size=%.2f/%.2f/%.2f hidden=%s",
        tostring(c.bVisible), tostring(expected), v.X,v.Y,v.Z,tostring(c.bHiddenInGame))
end
local function verifyActor(spot, stage)
    if not valid(spot) or spot:GetFullName():find("Default__",1,true) then return end
    local mesh=component(spot,"StaticMesh")
    if not mesh then return end -- same eligibility as applySpot during streaming
    local id=spot:GetFullName():match("[^%.]+$")
    local look=looks[prefs.look]
    local size=prefs.enabled and prefs.size/100 or 1
    local gate=component(spot,"NS_SingleStar") or component(spot,"NS_Dungeon_Gate_In_WorldTree")
    local bubbles=component(spot,"Niagara")
    local custom=prefs.enabled and look.layers~=nil
    local g,gs=checkFX(gate,prefs.enabled and not custom,custom and 1 or size)
    local b,bs=checkFX(bubbles,not prefs.enabled,1)
    local extra=true
    for i=1,#tags do
        local layer=custom and look.layers[i]
        local c=findMarker(gate,i)
        if layer then
            extra=extra and checkFX(c,true,size*layer.width,size*layer.height) and matches(c,layer,size)
        elseif c then extra=false end
    end
    if not (mesh and g and b and extra) then
        log(stage.." mismatch "..id.." marker="..tostring(extra).." mesh="..tostring(mesh~=nil).." gate["..gs.."] bubbles["..bs.."]")
    end
    return g and b and extra,mesh
end
local function scheduleCheck()
    revision=revision+1
    local now=revision
    ExecuteInGameThreadWithDelay(750,function()
        if not current() or revision~=now then return end
        local total,matched,verified,wrong=0,0,0,0
        local counts={0,0}
        local function material(mesh)
            local mat=mesh:GetMaterial(0)
            if not valid(mat) then return end
            return mat:K2_GetScalarParameterValue(FName("Base Emissive Intensity")),
                mat:K2_GetScalarParameterValue(FName("Base Color Intensity"))
        end
        local expected,color=0,1
        for r=1,2 do
            local ok,spots=pcall(FindAllOf,prefix..r.."_C")
            if ok and type(spots)=="table" then
                for _,spot in ipairs(spots) do
                    local success,good,mesh=pcall(verifyActor,spot,"Settled")
                    if not success then log("Readback error "..tostring(good)) end
                    if good~=nil then
                        total=total+1
                        counts[r]=counts[r]+1
                        if success and good then matched=matched+1 end
                        if mesh then
                            local read,glow,base=pcall(material,mesh)
                            if read and type(glow)=="number" and type(base)=="number" then
                                if math.abs(glow-expected)<.001 and math.abs(base-color)<.001 then
                                    verified=verified+1
                                else
                                    wrong=wrong+1
                                    if wrong==1 then log("Material mismatch glow="..glow.." base="..base) end
                                end
                            elseif total==1 then log("Material read unavailable "..tostring(glow)) end
                        end
                    end
                end
            end
        end
        log(string.format("Settled | %s | size %d | components %d/%d materials %d/%d wrong %d | rank1=%d rank2=%d",
            prefs.enabled and looks[prefs.look].name or "Off",prefs.size,matched,total,verified,total,wrong,counts[1],counts[2]))
    end)
end

local function preview(reason)
    reason=reason or "Preview"
    loaded,failed = 0,0
    local look=looks[prefs.look]
    local sys
    if prefs.enabled and look.layers then
        local ok,result=pcall(resolve,look)
        if ok then sys=result else log(tostring(result)) end
    end
    for rank=1,2 do
        local ok, actors = pcall(FindAllOf,prefix..rank.."_C")
        if ok and type(actors)=="table" then
            for _,spot in ipairs(actors) do
                local success, applied = pcall(applySpot,spot,sys)
                if not success or applied==false then
                    failed=failed+1
                    if debug_enabled and failed<=3 then
                        if success then pcall(verifyActor,spot,reason)
                        else log("Preview error: "..tostring(applied)) end
                    end
                elseif applied then loaded=loaded+1 end
            end
        elseif not ok then failed=failed+1; log(tostring(actors)) end
    end
    if debug_enabled then scheduleCheck() end
    log(string.format("%s | %s | size %d | %d applied, %d failed",
        reason,prefs.enabled and looks[prefs.look].name or "Off",prefs.size,loaded,failed))
end

-- All widget construction and all actor changes occur on the game thread.
local palette = {
    ink={.009,.022,.040,.96}, header={.016,.092,.14,.98}, row={.033,.065,.099,.96},
    focus={.04,.30,.38,1}, line={.11,.24,.32,1}, aqua={.04,.84,1,1},
    white={.95,.98,1,1}, dim={.24,.35,.43,1}, amber={1,.59,.16,1},
    flare={.03,.63,.87,.65}, shadow={0,.004,.012,.35},
}
local function assetOf(path)
    local name=path.."."..path:match("[^/]+$")
    local obj=StaticFindObject(name)
    if not valid(obj) then obj=LoadAsset(name) end
    if valid(obj) then return obj end
end
local function color(id)
    local p=palette[id]
    return {R=p[1],G=p[2],B=p[3],A=p[4]}
end
local function tintText(t,id)
    t:SetColorAndOpacity({SpecifiedColor=color(id),ColorUseRule=0})
end
local function fill(img,id) img:SetColorAndOpacity(color(id)) end
local function label(t,s) t:SetText(FText(s)) end
local function layout()
    local w = FindFirstOf("WBP_PalOverallUILayout_C")
    if valid(w) and valid(w.WidgetTree) and valid(w.WidgetTree.RootWidget) then return w end
end
local panelID="VFSS.Appearance."
local function mode(pc,open)
    local lib=StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    if open then
        lib:SetInputMode_GameAndUIEx(pc,nil,0,false,false)
    else
        lib:SetInputMode_GameOnly(pc,false)
    end
    pc.bShowMouseCursor=open
end
local function cleanup()
    local w=layout()
    if not w then return end
    local root=w.WidgetTree.RootWidget
    for i=root:GetChildrenCount()-1,0,-1 do
        local child=root:GetChildAt(i)
        local id
        if child:GetFullName():match("%.CanvasPanel_%d+$") and child:GetChildrenCount()>0 then
            id=child:GetChildAt(0).ToolTipText:ToString()
        end
        if id==panelID.."mouse" or id==panelID.."keys" then
            child:RemoveFromParent()
            if id==panelID.."mouse" then
                local pc=require("UEHelpers").GetPlayerController()
                if valid(pc) then mode(pc,false) end
            end
        end
    end
end
local function closePanel()
    local p=panel
    panel=nil
    if p then
        if valid(p.box) then p.box:RemoveFromParent() end
        if p.mouse and valid(p.pc) then mode(p.pc,false) end
    end
end
local function build(w)
    local tree=w.WidgetTree
    local p={buttons={}}
    local font=assetOf("/Game/Pal/Font/Ft_PalDefaultFont")
    panel=p
    local classes={}
    local function create(kind)
        if not classes[kind] then classes[kind]=StaticFindObject("/Script/UMG."..kind) end
        return StaticConstructObject(classes[kind],tree)
    end
    local box=create("CanvasPanel")
    p.box=box
    box:SetVisibility(1)
    local parent=tree.RootWidget:AddChildToCanvas(box)
    parent:SetAnchors({Minimum={X=1,Y=1},Maximum={X=1,Y=1}})
    parent:SetAlignment({X=1,Y=1})
    parent:SetPosition({X=-38,Y=-305})
    parent:SetSize({X=380,Y=154})
    parent:SetZOrder(30000)
    local function place(o,x,y,width,height,interactive)
        if not interactive then o:SetVisibility(3) end
        local slot=box:AddChildToCanvas(o)
        slot:SetPosition({X=x,Y=y})
        slot:SetSize({X=width,Y=height})
        return o
    end
    local function rect(x,y,width,height,id)
        local img=create("Image")
        fill(img,id)
        return place(img,x,y,width,height)
    end
    local function text(s,x,y,width,size,id,align,regular)
        local t=create("TextBlock")
        if font then t.Font.FontObject=font end
        t.Font.Size=size
        if regular then t.Font.TypefaceFontName=FName("Regular") end
        t:SetJustification(align or 0)
        tintText(t,id)
        label(t,s)
        return place(t,x,y,width,math.ceil(size*2.1))
    end
    local function hit(action,x,y,width,height)
        local button=create("Button")
        button:SetRenderOpacity(0)
        button.bIsFocusable=false
        place(button,x,y,width,height,true)
        p.buttons[action]=button
    end
    -- Keep the reload tag on a non-interactive child.
    local shadow=rect(4,5,380,154,"shadow")
    shadow:SetToolTipText(FText(panelID.."keys"))
    rect(0,0,380,154,"ink")
    rect(0,0,380,48,"header")
    rect(0,47,380,1,"line")
    rect(0,0,4,48,"aqua")
    local function icon(asset,x,y,width,height,tint)
        local tex=assetOf("/Game/Pal/Texture/UI/"..asset)
        if not tex then return end
        local img=rect(x,y,width,height,tint)
        img:SetBrushFromTexture(tex,false)
        return img
    end
    icon("Main_Menu/T_prt_text_base_flare",0,0,300,47,"flare")
    icon("InGame/T_prt_option_symbol",13,10,28,28,"aqua")
    p.title=text("Salvage Spots",50,8,268,18,"white")
    p.closeBG=rect(336,7,35,34,"row")
    text("×",336,6,35,20,"white",1)
    hit("close",330,0,50,47)
    rect(9,56,362,42,"row")
    rect(9,101,362,43,"row")
    text("Marker",22,65,112,14,"white")
    p.sizeTitle=text("Size",22,111,110,14,"white")
    local function arrow(x,left)
        local img=icon("Main_Menu/T_prt_option_arrow",x,67,20,20,"aqua")
        if img then
            if not left then img:SetRenderTransformAngle(180) end
        else text(left and "<" or ">",x,63,20,16,"aqua",1) end
        return img
    end
    p.left=arrow(147,true)
    p.right=arrow(337,false)
    p.marker=text("",175,64,154,15,"white",1)
    hit("prev",132,56,52,42)
    hit("next",184,56,187,42)
    rect(145,121,148,4,"line")
    p.track=rect(145,121,148,4,"aqua")
    p.thumb=icon("Main_Menu/T_prt_option_slider_thumb",135,112,21,22,"white")
    p.slider=create("Slider")
    p.slider.IsFocusable=false
    p.slider:SetSliderBarColor(color("line"))
    p.slider:SetSliderHandleColor(color("aqua"))
    if p.thumb then p.slider:SetRenderOpacity(0) end
    place(p.slider,136,104,166,38,true)
    p.size=text("",300,111,58,14,"white",2)
    do
        local pc=require("UEHelpers").GetPlayerController()
        if valid(pc) and not pc.bShowMouseCursor then
            local ok,err=pcall(mode,pc,true)
            if ok then
                p.pc=pc
                p.mouse=true
                shadow:SetToolTipText(FText(panelID.."mouse"))
            else
                pcall(mode,pc,false)
                error("Could not enable mouse input "..tostring(err))
            end
        end
    end
    box:SetVisibility(4)
end

local function draw()
    local p=panel
    label(p.title,saveFailed and "Save failed" or failed>0 and "Marker unavailable" or "Salvage Spots")
    tintText(p.title,(saveFailed or failed>0) and "amber" or "white")
    label(p.marker,prefs.enabled and looks[prefs.look].name or "Off")
    local f=(prefs.size-25)/175
    p.slider:SetValue(f)
    p.slider:SetIsEnabled(prefs.enabled)
    local tint=prefs.enabled and "white" or "dim"
    tintText(p.sizeTitle,tint)
    tintText(p.size,tint)
    label(p.size,prefs.enabled and (prefs.size.."%") or "--")
    p.track.Slot:SetSize({X=148*f,Y=4})
    fill(p.track,prefs.enabled and "aqua" or "dim")
    if p.thumb then
        p.thumb.Slot:SetPosition({X=135+148*f,Y=112})
        fill(p.thumb,tint)
    end
end
local function persist()
    local ok,written=pcall(savePrefs)
    saveFailed=not (ok and written)
    if saveFailed then
        log("Autosave failed for "..tostring(path).." | "..tostring(written))
    else
        log(string.format("Saved | enabled %d look %d size %d",
            prefs.enabled and 1 or 0,looks[prefs.look].id,prefs.size))
    end
end
local function close()
    if saveFailed then
        persist()
        if saveFailed then notice("Could not save settings. Changes last until reload.") end
    end
    closePanel()
end
local function changed()
    preview()
    persist()
    draw()
end
local function action(key)
    if key=="close" then close();return end
    -- Off occupies position zero, outside the list of saved marker IDs.
    local pos=prefs.enabled and prefs.look or 0
    pos=(pos+(key=="next" and 1 or -1))%(#looks+1)
    prefs.enabled=pos~=0
    if prefs.enabled then prefs.look=pos end
    changed()
end
local function guarded(fn)
    if not current() then return end
    local ok,e=pcall(fn)
    if not ok then
        log("Panel error: "..tostring(e))
        pcall(closePanel)
        pcall(preview)
        notice("Panel closed after an error. See UE4SS.log.")
    end
end
-- UE4SS doesn't expose UMG's multicast delegates to Lua. Sample these four
-- controls only while the panel is open, and touch actors only on a change.
local function poll(p)
    if panel~=p or not current() then return end
    guarded(function()
        if not valid(p.box) or not valid(p.box:GetParent()) then close();return end
        local pressed,hover
        for name,button in pairs(p.buttons) do
            if button:IsHovered() then hover=name end
            if button:IsPressed() then pressed=name end
        end
        if hover~=p.hover then
            p.hover=hover
            fill(p.closeBG,hover=="close" and "focus" or "row")
            if p.left then fill(p.left,hover=="prev" and "white" or "aqua") end
            if p.right then fill(p.right,hover=="next" and "white" or "aqua") end
        end
        if pressed and pressed~=p.held then action(pressed) end
        p.held=pressed
        if panel~=p then return end
        if prefs.enabled then
            local value=math.floor((25+p.slider:GetValue()*175)/5+.5)*5
            if value~=prefs.size then prefs.size=value;changed() end
        end
        ExecuteInGameThreadWithDelay(24,function() poll(p) end)
    end)
end
local function open()
    local w=layout()
    if not w or not w:IsInViewport() then notice("Enter a world before opening the panel.");return end
    preview("Opened")
    build(w)
    draw()
    poll(panel)
end
-- EnterChat receives the local player's outgoing FText before normal chat.
-- Never inspect incoming messages or retain chat text after this callback.
local chatPath="/Script/Pal.PalPlayerState:EnterChat"
local function handleChat(context,message)
    if not current() then return end
    local sender=context:get()
    local pc=require("UEHelpers").GetPlayerController()
    if not valid(sender) or not valid(pc) then return end
    local owner=pc:GetPalPlayerState()
    if not valid(owner) or sender:GetFullName()~=owner:GetFullName() then return end
    if not message:get():ToString():match("^%s*/salvagefx%s*$") then return end
    message:set(FText(""))
    if message:get():ToString()~="" then
        log("Could not clear /salvagefx in local chat")
        return
    end
    log("Local /salvagefx received and cleared")
    -- Let chat release the mouse and keyboard before showing the dialog.
    ExecuteInGameThreadWithDelay(150,function()
        if current() and not panel then guarded(open) end
    end)
end
local hooked,hookError=pcall(RegisterHook,chatPath,function(context,message)
    local ok=pcall(handleChat,context,message)
    if not ok then log("Could not process local chat command") end
end)
if hooked then log("Chat command ready | /salvagefx")
else log("Chat hook unavailable | "..tostring(hookError)) end

-- Delay until components are initialized. Coalesce bursts of streamed spots.
local queued=false
local function stream()
    if not current() then return true end
    if queued then return end
    queued=true
    ExecuteInGameThreadWithDelay(400,function()
        queued=false
        if not current() then return end
        preview("Stream")
        if panel then guarded(draw) end
    end)
end
for rank=1,2 do
    local n=prefix..rank.."_C"
    local asset=prefix..rank
    local ok,err=pcall(NotifyOnNewObject,
        "/Game/Pal/Blueprint/MapObject/Object/FIshing/"..asset.."."..n,stream)
    if not ok then log("Streaming registration failed for "..n..": "..tostring(err)) end
end
ExecuteInGameThread(function()
    if current() then
        local ok,err=pcall(cleanup)
        if not ok then log("Cleanup: "..tostring(err)) end
        preview("Loaded")
        log("Appearance loaded | autosave on")
    end
end)
