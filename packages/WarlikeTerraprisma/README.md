# Combat Targeting for Terraprisma & Drone Launcher

Release `0.1.0` targets Palworld `1.1.0.106683` with
UE4SS 4.0.0. The source was recovered from Workshop item `3784485967`
version `0.1.0-dev.7`. The subscribed and installed copies matched.

The mod follows the player's Pal orders. Defensive mode keeps the
game's normal targeting rules. Aggressive mode allows automatic
selection and peaceful mode suppresses it. An explicit target takes
priority until cleared or defeated.

## Development

Run `./scripts/package-targeting-salvage-dev.ps1` from the repository
root. The test ZIP appears in this project's ignored `dist` directory.
To test edits in a running session, save the deployed file under
`Mods/NativeMods/UE4SS/Mods/WarlikeTerraprisma/Scripts/main.lua`.
Keep the source in this project up to date. The loader reinstalls
the Workshop copy on startup when DebugMode is enabled.

The game still uses the same two searches in the blade Blueprint.
The drone inherits that Blueprint. Both searches construct the
hate-list option. The mod now checks that flag and rejects missing
range or angle parameters. Reload invalidates old callbacks and
unregisters prior hook IDs. If a required hook fails, the other hooks
stay inactive. There is one deferred refresh per load.

## Verification

Run `lua packages/WarlikeTerraprisma/tests/reload.lua` with Lua 5.4
from the repository root. The mock test covers both actors, Pal orders,
target cleanup, partial registration and repeated loading.

On Palworld 1.1, the managed install manifest and installed Lua hash
matched the 0.1.0-dev.8 test build. The UE4SS log confirmed five native hooks at startup,
then their removal and five fresh registrations after a live file change.
The live check covered aggressive targeting with Terraprisma. The drone
and remaining command modes still need in-world verification.
