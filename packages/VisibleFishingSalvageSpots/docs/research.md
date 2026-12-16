# Research

## Goal

Make active fishing salvage spots easier to notice from a distance and against
visually busy water.

## Candidate assets or hooks

- `Pal/Content/Pal/Model/Other/SalvageSpot/SM_SalvageSpot`
- `Pal/Content/Pal/Model/Other/SalvageSpot/Material/MI_PalProp_SalvageSpot`
- `Pal/Content/Pal/Model/Other/SalvageSpot/Material/MI_PalProp_SalvageSpot_Rank2`

Start with a Paks-based asset override. Prefer a high-contrast emissive cue or
vertical beam that remains readable in daylight, at night, and through water
surface reflections.

## First implementation

The salvage materials inherit from
`Pal/Content/Pal/Material/Prop/MI_PalPropBase`, whose parent material
`M_PalLit` exposes `Base Color Intensity` and `Base Emissive Intensity`.

Build `0.1.0-dev.1` overrides those two scalar parameters on both salvage
material instances:

- Base Color Intensity: `2.0`
- Base Emissive Intensity: `8.0`

This changes four files (`.uasset` and `.uexp` for each material instance) and
does not replace the mesh or textures.

## Final marker implementation

Release `1.1.0` uses Palworld's built-in Dungeon Gate in World Tree marker,
selected after in-game comparison:

- Source Niagara system:
  `Pal/Content/Pal/Effect/Common/Dungeon_Gate/NS_Dungeon_Gate_In_WorldTree`
- No Niagara or ray-material asset is packaged by the mod.

The normal and Rank 2 salvage treasure actors already contain a Niagara
component. Their original `NS_SingleStar` references are repointed to the
original dungeon-gate system, avoiding additional Blueprint runtime logic,
unsafe cooked-Niagara cloning, and unstable UE4SS runtime asset swaps. The
system retains its original appearance.

## Palworld 1.1 rebuild

The earlier actor exports were each 170 bytes shorter than the 1.1
versions. Rebuild both actors from the installed game. Only redirect the
Niagara system import and its package. Preserve the component name,
Blueprint bytecode and other exports. The original actor imports
`NS_SingleStar`, while the old tool expected an intermediate pickup-tower
effect. Keep the native material parameters when adding the two scalars.

## Dependencies

- Palworld 1.1.0.106683 game files at the configured `GamePath`.
- FModel and local mappings for asset discovery.
- repak for extraction and packaging.

## Compatibility notes

- Client-side visual behavior only.
- Do not modify loot tables, spawn logic, interaction range, or save data.
- Keep original extracted files under `work/original` and generated overrides
  under `work/staging`.
- If the chosen material or effect is shared with unrelated world objects,
  patch the owning salvage-spot asset instead of globally replacing it.
- Both overridden materials are dedicated to the salvage-spot model family.
