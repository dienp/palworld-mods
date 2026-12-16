# Palworld 1.1 compatibility

- Game `1.1.0.106683`, Steam build `27199634`
- Mod `1.1.1`, production settings, Workshop item `3770281347`
- Archive `VisibleFishingSalvageSpots_1.1.1_P.pak`
- SHA-256 `5B3508652A5B9E662863998AA7C74135B6704CE6E58754394AFB03D10B930ECD`

## Offline checks passed

The two actor export files match the original 1.1 files byte for byte
(2,449 bytes for Rank 1 and 2,433 bytes for Rank 2). Reopening each
actor confirmed that its original star component resolves to the built-in
World Tree effect. Both materials retain the refraction parameter and
use color intensity 2 and emissive intensity 8.

The V8B archive mounts at `../../../`. It contains exactly four asset
pairs. All eight files matched staging after extraction. Repacking with
a single writer reproduced the SHA-256 above.

## Development loader check

UE4SS 4.0.0 loaded the preview from development package `1.1.2-dev.1`.
The managed manifest lists the pak and Lua entry point. Both deployed
hashes matched the package. Saving the deployed script triggered a live
reload at the title screen. No salvage spots were loaded there.

The loader restored an old 1.1.0 pak from a prior installation backup
during the upgrade. Check that only 1.1.1 is present in the mounted
directory before assessing the marker in a fresh session.

## In-world checks pending

After deployment, check the installed pak hash and managed install
manifest. Confirm the following in a world with this mod enabled.

- Normal and Rank 2 salvage spots show the marker at a distance.
- Special fishing spots keep their usual appearance.
- The minigame runs and the spot clears after a successful salvage.
- Disabling the mod and restarting restores the original visuals.

## Live appearance panel test

On Steam build 27199634 with UE4SS 4.0.0, the 1.1.2-dev.2 Lua panel
loaded into the existing session without a restart. It attached to
`WBP_PalOverallUILayout_C` and rendered at 1920 x 1080. The active
Rank 2 actor had the World Tree system on `NS_SingleStar` and the
treasure bubble system on `Niagara`.

The live check exercised all four combinations, Off, brightness 95%,
size 105%, and Cancel. The component visibility and relative scale
readbacks passed on five loaded spots. The script restored the
initial settings and cursor state. A temporary settings file passed
two writes and a readback. The test used the same Lua actions as the
controls. Physical mouse interaction
still needs player verification.

## Autosave and marker checks

During a second live test, the keyboard cycled World Tree, Beacon,
Bubbles and Glow only without Apply. The gate disappeared at the
nearby spot on switching to Bubbles. All seven loaded Rank 2 spots
matched the selected visibility, scale and both material scalar values
750 ms after each selection. An earlier transient Bubbles failure on
one spot did not recur with per-actor diagnostics enabled.

With 1.1.2-dev.3, a Right action changed World Tree to Beacon and
saved the selection while the panel was open. A Lua reload read
Beacon at 100% brightness and 200% size. After restoring World Tree,
the unmodified test build reloaded with the original settings. Both
readbacks matched all seven spots. The final settings file matched
the pre-test file byte for byte. A fresh game launch remains untested.

The offline test exercises both ranks, autosave before closing, F8
and F9, reloads, retry on write failure, streaming and reset.

## Five-marker review build

In 1.1.2-dev.4, World Tree, Cyan Gate, Twin Lights, Aurora and Spire
each passed a live check on seven Rank 2 spots at 200% brightness and
size. The 750 ms checks covered the expected child effects, relative
positions and scales, native visibility and mesh material parameters.
The nearby and distant markers were visible in the same view. A full
camera orbit, live Rank 1 spots and a fresh game launch remain untested.

The panel attaches up to two Niagara components per spot using
`SpawnSystemAttached`. It tags these components for reuse and removes
them on marker change or disable. The two gates and white sparkle
system have no camera scale maintenance or camera query modules in
the inspected data. The settings do not use the player camera.
The test ZIP contains the original mod pak and the development Lua
script. All particle systems come from the installed game.

The offline test covers old preference IDs, missing asset fallback,
cycling all five markers, child cleanup, reload and streaming on both ranks.

## Compact panel, 1.1.2-dev.8

In the live session, the local EnterChat hook cleared the outgoing
`/salvagefx` text and opened the panel about 170 ms later. The final
panel uses the same hook and has no keybindings. Offline tests exercise
local and remote senders, unrelated messages, both arrows, Off, size,
close, failed writes and migration from settings that include brightness.

The gate systems returned zero material slots. Changing their particle
counts did not dim the gate in the live test. The panel therefore omits
brightness. It keeps the mesh at base color intensity 1 and emissive 0.
The live 1080p check showed the compact panel above the lower-right HUD.
Seven Rank 2 spots matched Bloom at 50% and both mesh scalar values.
Diagnostic totals now use the same mesh eligibility check as application.
After a full restart, the mod restored Halo at 50% and the chat command
opened the panel. Separate multiplayer server policies remain untested.

## Release 1.1.2

The release pairs the verified 1.1.1 pak with the compact panel.
Diagnostics and delayed verification scans are disabled. Offline tests
cover both ranks and the release script. Live testing used dev.8.
