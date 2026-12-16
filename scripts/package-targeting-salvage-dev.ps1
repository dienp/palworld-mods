#Requires -Version 7.0
param([ValidateSet('VisibleFishingSalvageSpots','WarlikeTerraprisma')][string[]] $Packages = @('VisibleFishingSalvageSpots','WarlikeTerraprisma'))
# Build the two local test ZIPs without touching Steam or the game installation.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
foreach ($name in $Packages) {
    $project = Join-Path $root "packages/$name"
    $payload = "$project/package/$name"
    $info = Get-Content "$payload/Info.json" -Raw | ConvertFrom-Json
    $files = [ordered]@{ 'thumbnail.png' = "$payload/thumbnail.png" }
    $release = [version]$info.Version
    $info.Version = "$($release.Major).$($release.Minor).$($release.Build + 1)-dev.1"
    $info.DebugMode = $true
    $dist = "$project/dist"
    $stage = "$dist/$name-$($info.Version)"
    New-Item -ItemType Directory -Force "$stage/Scripts" | Out-Null
    $lua = Get-Content "$payload/Scripts/main.lua" -Raw
    if ($name -eq 'VisibleFishingSalvageSpots') {
        $config = Get-Content "$project/mod-project.json" -Raw | ConvertFrom-Json
        $pakName = "$($name)_$($config.PakVersion)_P.pak"
        if (!(Test-Path "$payload/Paks/$pakName")) { throw "Build $pakName with scripts/build-pak.ps1 first." }
        $files["Paks/$pakName"] = "$payload/Paks/$pakName"
        $lua = $lua.Replace('local debug_enabled, debug_notifications, debug_console = false, false, false',
                            'local debug_enabled, debug_notifications, debug_console = true, true, true')
    } else {
        foreach ($flag in 'debug_enabled','debug_notifications','debug_console') {
            $lua = $lua.Replace("local $flag = false", "local $flag = true")
        }
        $lua = $lua -replace 'local MOD_VERSION = "[^"]+"', ('local MOD_VERSION = "' + $info.Version + '"')
    }
    if ($lua -notmatch 'local debug_enabled[^\n]*= true') { throw "Could not enable diagnostics for $name" }
    $lua | Set-Content "$stage/Scripts/main.lua" -NoNewline -Encoding utf8
    foreach ($entry in $files.GetEnumerator()) {
        $dest = Join-Path $stage $entry.Key
        New-Item -ItemType Directory -Force (Split-Path -Parent $dest) | Out-Null
        Copy-Item -LiteralPath $entry.Value -Destination $dest
    }
    $files["Scripts/main.lua"] = "$stage/Scripts/main.lua"
    $info | ConvertTo-Json -Depth 8 | Set-Content "$stage/Info.json" -Encoding utf8
    $files['Info.json'] = "$stage/Info.json"
    $zip = "$stage.zip"
    Compress-Archive -Path "$stage/*" -DestinationPath $zip -Force
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        if (Compare-Object @($files.Keys) @($archive.Entries.FullName) -CaseSensitive) {
            throw "Unexpected files in $zip"
        }
        foreach ($entry in $archive.Entries) {
            $stream = $entry.Open()
            try {
                if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash $files[$entry.FullName]).Hash) {
                    throw "Archive verification failed for $($entry.FullName)"
                }
            } finally { $stream.Dispose() }
        }
    } finally { $archive.Dispose() }
    Get-FileHash $zip
}
