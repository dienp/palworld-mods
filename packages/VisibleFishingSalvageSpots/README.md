# Visible Fishing Salvage Spots

Version `1.1.2` targets Palworld `1.1.0.106683` (Steam build `27199634`)
and requires UE4SS 4.0.0. Type `/salvagefx` in chat to customize the
markers on normal and Rank 2 salvage spots.

## Package

Install the full `package/VisibleFishingSalvageSpots` payload with both
`Scripts/main.lua` and `Paks/VisibleFishingSalvageSpots_1.1.1_P.pak`.
The pak version stays at 1.1.1 because the panel update only changed Lua
and the manifest. Build the pak locally after cloning. Remove any older
copy of the mod before testing and restart Palworld after changing paks.

## Rebuild

From this project directory, use PowerShell 7, .NET 8, repak 0.2.3 with
Oodle support, and a local Palworld mappings file.

```powershell
./scripts/build-pak.ps1 -GamePath $gameRoot -RepakPath $repakExe -MappingsPath $usmap
```

The script reads the installed game pak, checks the game revision and
marker assets, then verifies both actors and materials before copying the
pak into the payload. Extracted originals and intermediate files stay in
the ignored `work` directory. See [test results](docs/testing.md).

## In-game appearance panel

In a world, submit `/salvagefx` in chat to open the panel. The client
checks the local player's outgoing text. Only the exact command opens
the panel. No keybindings, subcommands or Unreal console are required.
The mod does not request server administrator access. Chat must be
available and must reach the local Palworld chat function.

The compact panel sits above the lower-right HUD. Click the arrows to
cycle markers or choose **Off**. Drag **Size** to scale the marker from
25% to 200%. Click **Ã—** to close. Edits apply immediately to loaded
Rank 1 and Rank 2 spots and save automatically.

| Marker | Appearance |
| --- | --- |
| Bloom | Broad pink gate |
| Tide | Bright blue-green gate |
| Twins | Two slim shafts of pink and cyan light |
| Halo | Cyan column inside a low pink ring |
| Beam | Slender pink column with white sparkles |

All five markers attach to the spot and use fixed dimensions in the
world. The two shafts can overlap when viewed end-on. Older Beacon,
Bubbles and Glow only selections load as Bloom. Saved size and enabled
state carry over. The panel ignores legacy brightness values and uses
neutral lighting for the salvage mesh. **Off** hides the gate and
restores the ordinary bubbles. Restoring the original star requires
disabling the pak and restarting.

The client saves preferences in `%LOCALAPPDATA%\VisibleFishingSalvageSpots.ini`
and loads them at startup or on Lua reload. All characters on this Windows
profile share them. Newly streamed spots receive the current selection.
A failed save displays a warning and is retried on close.

From the repository root, use PowerShell 7 to build the test ZIP.

```powershell
./scripts/package-targeting-salvage-dev.ps1 -Packages VisibleFishingSalvageSpots
```

The test ZIP enables diagnostics in a copy of the release script.
Run `lua packages/VisibleFishingSalvageSpots/tests/reload.lua` from the
repository root for the offline release panel tests.
