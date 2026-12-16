-- Run with Lua 5.4 from the repository root. Preferences stay in a temp file.
local path = "packages/VisibleFishingSalvageSpots/package/VisibleFishingSalvageSpots/Scripts/main.lua"
local file = os.tmpname()
local chat, delayed, notifications, buttons, sliders
local root = {GetChildrenCount=function() return 0 end}
local pc = {bShowMouseCursor=false}
local noop = function() end
local function widget(o)
    o=o or {}
    function o:IsValid() return true end
    function o:GetParent() return root end
    function o:AddChildToCanvas(child)
        child.Slot=widget()
        return child.Slot
    end
    function o:IsHovered() return self.pressed end
    function o:IsPressed() return self.pressed end
    function o:SetValue(n) self.value=n end
    function o:GetValue() return self.value end
    function o:SetRelativeScale3D(v) self.RelativeScale3D=v end
    function o:SetVisibility(v) self.bVisible=v end
    function o:SetScalarParameterValueOnMaterials(name,v) self[name]=v end
    function o:GetMaterial() return self end
    function o:K2_GetScalarParameterValue(name) return self[name] end
    o.Font={}
    o.RelativeScale3D={X=1,Y=1,Z=1}
    return setmetatable(o,{__index=function(_,name)
        if name:match("^Set") or name=="RemoveFromParent" then return noop end
    end})
end
widget(pc)
local owner=widget({GetFullName=function() return "local" end})
function pc:GetPalPlayerState() return owner end
widget(root)
local layout=widget({WidgetTree=widget({RootWidget=root}),IsInViewport=function() return true end})
local actors={}
for i=1,2 do
    actors[i]=widget({StaticMesh=widget(),NS_SingleStar=widget(),Niagara=widget(),
        GetFullName=function() return "Rank"..i end,
        GetPropertyValue=function(self,name) return self[name] end})
end
local denySave=false
local noAsset=false
local function fakeSystem(path)
    if noAsset then return nil end
    return widget({GetFullName=function() return "NiagaraSystem "..path end})
end
local library=widget()
function library:SpawnSystemAttached(sys,gate,socket,pos)
    local c=widget({Asset=sys,RelativeLocation=pos})
    function c:ComponentHasTag(tag) return self.ComponentTags[1]==tag end
    function c:GetOwner() return gate end
    function c:K2_DestroyComponent(owner)
        assert(owner==gate)
        for i,v in ipairs(gate.children) do
            if v==self then table.remove(gate.children,i);return end
        end
        error("unexpected removal")
    end
    assert(#gate.children<2,"duplicate effect")
    table.insert(gate.children,c)
    return c
end
for _,a in ipairs(actors) do
    local gate=a.NS_SingleStar
    gate.children={}
    gate.AttachChildren={GetArrayNum=function() return #gate.children end}
    function gate:GetChildComponent(i) return self.children[i+1] end
end
local function run()
    chat, notifications, delayed, buttons, sliders = nil, {}, {}, {}, {}
    local function id(x) return x end
    local function temp(name)
        return name:gsub("^test\\VisibleFishingSalvageSpots%.ini",function() return file end)
    end
    local env=setmetatable({
        os={getenv=function() return "test" end,remove=function(n) return os.remove(temp(n)) end,
            rename=function(a,b) return os.rename(temp(a),(temp(b))) end},
        io={open=function(n,m)
            if denySave and m=="w" then return nil end
            return io.open(temp(n),m)
        end},
        FName=id,FText=function(v) return {ToString=function() return v end} end,LoadAsset=fakeSystem,
        StaticFindObject=function(name)
            if name:find("/Game/Pal/",1,true) then return nil end
            if name:find("NiagaraFunctionLibrary",1,true) then return library end
            return widget({class=name})
        end,
        StaticConstructObject=function(kind)
            local c=widget()
            if kind.class=="/Script/UMG.Button" then buttons[#buttons+1]=c end
            if kind.class=="/Script/UMG.Slider" then sliders[#sliders+1]=c end
            return c
        end,
        FindFirstOf=function(name) if name=="WBP_PalOverallUILayout_C" then return layout end end,
        FindAllOf=function(name) return {actors[tonumber(name:match("Rank(%d)_C"))]} end,
        RegisterHook=function(path,fn)
            assert(path=="/Script/Pal.PalPlayerState:EnterChat" and not chat)
            chat=fn
            return 1,2
        end,
        ExecuteInGameThread=function(fn) fn() end,
        ExecuteInGameThreadWithDelay=function(ms,fn) delayed[ms]=fn end,
        NotifyOnNewObject=function(n,fn) table.insert(notifications,fn) end,
        require=function() return {GetPlayerController=function() return pc end} end,
    },{__index=_G})
    assert(loadfile(path,"t",env))()
end
local function send(text,sender)
    local m={value={ToString=function() return text end}}
    function m:get() return self.value end
    function m:set(v) self.value=v end
    chat({get=function() return sender or owner end},m)
    return m:get():ToString()
end
local function open()
    buttons,sliders={},{}
    assert(send("/salvagefx")=="")
    assert(delayed[150])()
    assert(#buttons==3 and #sliders==1 and pc.bShowMouseCursor)
end
local function click(i)
    buttons[i].pressed=true
    delayed[24]()
    buttons[i].pressed=false
    if pc.bShowMouseCursor then delayed[24]() end
end
local function verify(gate,bubble,glow,size)
    for _,a in ipairs(actors) do
        assert(a.NS_SingleStar.bVisible==gate and a.Niagara.bVisible==bubble)
        assert(math.abs(a.StaticMesh["Base Emissive Intensity"]-glow)<.001)
        local c=a.NS_SingleStar.children[1]
        if not gate and not bubble then
            assert(c and c.bVisible and c.Asset:GetFullName():find("NS_Dungeon_Gate_In%."))
            assert(c.RelativeScale3D.X==size and c.RelativeScale3D.Z==size*1.5)
        else
            assert(not c and a.NS_SingleStar.RelativeScale3D.X==size)
        end
    end
end
local function checkFile(expected)
    local f=assert(io.open(file,"r"))
    assert(f:read("a")==expected)
    f:close()
end
for legacy=1,4 do
    local f=assert(io.open(file,"w"))
    f:write("enabled=1\nlook="..legacy.."\nbrightness=100\nsize=100\n")
    f:close()
    run()
    verify(true,false,0,1)
end
for _,msg in ipairs({"hello","/salvagefx next","/salvagefx prev","/salvagefx2","hey /salvagefx"}) do
    assert(send(msg)==msg and not delayed[150])
end
local other=widget({GetFullName=function() return "remote" end})
assert(send("/salvagefx",other)=="/salvagefx" and not delayed[150])
open()
assert(#notifications==2)
-- Buttons are close, previous and next, in that order.
noAsset=true
click(3)
verify(true,false,0,1)
noAsset=false
click(2)
verify(true,false,0,1)
click(3)
verify(false,false,0,1)
assert(delayed[750] == nil, "release should skip diagnostic scans")
checkFile("enabled=1\nlook=5\nsize=100\n")
click(1)
assert(not pc.bShowMouseCursor)
run()
verify(false,false,0,1)
open()
click(2)
click(2)
verify(false,true,0,1)
click(1)
run()
verify(false,true,0,1)
open()
click(3)
click(3)
sliders[1]:SetValue((105-25)/175)
delayed[24]()
checkFile("enabled=1\nlook=5\nsize=105\n")
assert(pc.bShowMouseCursor)
pc.bShowMouseCursor=false
run()
verify(false,false,0,1.05)
actors[1].NS_SingleStar.children={}
notifications[1]();notifications[2]();delayed[400]()
verify(false,false,0,1.05)
open()
click(2)
denySave=true
click(3)
verify(false,false,0,1.05)
checkFile("enabled=1\nlook=1\nsize=105\n")
denySave=false
click(1)
run()
verify(false,false,0,1.05)
open()
click(2)
for _,id in ipairs({5,6,7,8,0,1}) do
    click(3)
    assert(delayed[750] == nil, "release should skip diagnostic scans")
    if id==0 then
        checkFile("enabled=0\nlook=8\nsize=105\n")
    else
        checkFile("enabled=1\nlook="..id.."\nsize=105\n")
    end
    for _,a in ipairs(actors) do
        assert(#a.NS_SingleStar.children==(id<=1 and 0 or id==5 and 1 or 2))
    end
end
click(1)
os.remove(file);os.remove(file..".bak")
print("Compact chat-only panel, mouse controls, migration, streaming, autosave, retry and reload tests passed")
