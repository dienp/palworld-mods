#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $GamePath,
    [Parameter(Mandatory)][string] $RepakPath,
    [Parameter(Mandatory)][string] $MappingsPath
)

$ErrorActionPreference = 'Stop'
function Invoke-Checked([string] $Program, [string[]] $Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program exited with $LASTEXITCODE" }
}

$project = Split-Path -Parent $PSScriptRoot
$name = 'VisibleFishingSalvageSpots'
$payload = Join-Path $project "package/$name"
$info = Get-Content "$payload/Info.json" -Raw | ConvertFrom-Json
$configFile = Get-Content "$project/mod-project.json" -Raw | ConvertFrom-Json
$archive = "$($name)_$($configFile.PakVersion)_P.pak"
$gamePak = Join-Path $GamePath 'Pal/Content/Paks/Pal-Windows.pak'
$tool = "$project/src/$name.AssetTool"
$dll = "$tool/bin/Release/net8.0/$name.AssetTool.dll"
$work = Join-Path $project 'work'
$original = "$work/original"
$staging = "$work/staging"
$actors = 'Pal/Content/Pal/Blueprint/MapObject/Object/FIshing/BP_MapObject_TreasureBox_FishingJunkSpot_Junk'
$materials = 'Pal/Content/Pal/Model/Other/SalvageSpot/Material/MI_PalProp_SalvageSpot'
$marker = 'Pal/Effect/Common/Dungeon_Gate/NS_Dungeon_Gate_In_WorldTree'
$targets = @("$($actors)_Rank1", "$($actors)_Rank2", $materials, "$($materials)_Rank2")
$files = foreach ($target in $targets) { "$target.uasset"; "$target.uexp" }
$required = $files + @('Pal/Config/DefaultGame.ini', "Pal/Content/$marker.uasset", "Pal/Content/$marker.uexp")
$available = [Collections.Generic.HashSet[string]]::new([string[]](Invoke-Checked $RepakPath @('list', $gamePak)))
$includes = foreach ($file in $required) {
    if (!$available.Contains($file)) { throw "Missing game asset $file" }
    '-i'; $file
}

New-Item -ItemType Directory -Force $work | Out-Null
Invoke-Checked dotnet @('build', $tool, '-c', 'Release')
Invoke-Checked $RepakPath (@('unpack', $gamePak, '-f', '-o', $original) + $includes)
$config = Get-Content "$original/Pal/Config/DefaultGame.ini"
if ($config -notcontains "ProjectVersion=1.1.0.$($info.MinRevision)" -or
    $config -notcontains "revisionNum=$($info.MinRevision)") {
    throw 'Review the game revision before rebuilding these cooked overrides.'
}

foreach ($target in $targets) {
    $isActor = $target.StartsWith($actors)
    $mode = if ($isActor) { 'patch-actor' } else { 'material' }
    $output = "$staging/$target.uasset"
    Invoke-Checked dotnet @($dll, $mode, "$original/$target.uasset", $output, $MappingsPath)
    $json = "$work/$(Split-Path $target -Leaf).patched.json"
    Invoke-Checked dotnet @($dll, 'inspect', $output, $json, $MappingsPath)
    $asset = Get-Content $json -Raw | ConvertFrom-Json -Depth 100
    if ($isActor) {
        $component = $asset.Exports | Where-Object ObjectName -eq 'NS_SingleStar_GEN_VARIABLE'
        $reference = ($component.Data | Where-Object Name -eq 'Asset').Value
        if ($reference -ge 0 -or $null -eq $reference) { throw "Missing component import in $target" }
        $system = $asset.Imports[-1 - $reference]
        if ($system.ClassName -ne 'NiagaraSystem' -or $system.ObjectName -cne (Split-Path $marker -Leaf) -or
            $asset.Imports[-1 - $system.OuterIndex].ObjectName -cne "/Game/$marker") {
            throw "Wrong marker import in $target"
        }
    } else {
        $scalars = ($asset.Exports[0].Data | Where-Object Name -eq 'ScalarParameterValues').Value
        $values = @{}
        foreach ($scalar in $scalars) {
            $details = ($scalar.Value | Where-Object Name -eq 'ParameterInfo').Value
            $key = ($details | Where-Object Name -eq 'Name').Value
            $values.Add($key, ($scalar.Value | Where-Object Name -eq 'ParameterValue').Value)
        }
        if (!$values.ContainsKey('RefractionDepthBias') -or $values['Base Color Intensity'] -ne 2 -or
            $values['Base Emissive Intensity'] -ne 8) { throw "Wrong material overrides in $target" }
    }
}

$pak = "$work/$archive"
# Serialize writes so repak doesn't vary the physical entry order between builds.
$threads = $env:RAYON_NUM_THREADS
try {
    $env:RAYON_NUM_THREADS = '1'
    Invoke-Checked $RepakPath @('pack', '--version', 'V8B', $staging, $pak)
} finally {
    $env:RAYON_NUM_THREADS = $threads
}
$entries = Invoke-Checked $RepakPath @('list', $pak)
if (Compare-Object $files $entries -CaseSensitive) { throw 'Unexpected archive contents' }
$details = Invoke-Checked $RepakPath @('info', $pak)
if ($details -notcontains 'mount point: ../../../') { throw 'Wrong archive mount point' }
Invoke-Checked $RepakPath @('unpack', $pak, '-f', '-o', "$work/verified")
foreach ($file in $files) {
    if ((Get-FileHash "$work/verified/$file").Hash -ne (Get-FileHash "$staging/$file").Hash) {
        throw "Archive mismatch for $file"
    }
}
if (Get-ChildItem "$payload/Paks/*.pak" | Where-Object Name -ne $archive) {
    throw 'Move the previous pak out of the payload before replacing it.'
}
New-Item -ItemType Directory -Force "$payload/Paks" | Out-Null
Copy-Item -LiteralPath $pak -Destination "$payload/Paks/$archive"
Get-FileHash "$payload/Paks/$archive"
