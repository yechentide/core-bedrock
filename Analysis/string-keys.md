# String Key Types

Fixed string keys.

## NBT Keys

See `nbt-keys.md` for the combined NBT key summary.

| Case | Raw key | Description |
|---|---|---|
| `autonomousEntities` | `AutonomousEntities` | `AutonomousEntityList`. |
| `biomeData` | `BiomeData` | Snow accumulation and related biome data. |
| `levelChunkMetaDataDictionary` | `LevelChunkMetaDataDictionary` | Header-prefixed NBT. Contains height range, base game version, generation seed, and related metadata. |
| `mobevents` | `mobevents` | Dragon, patrol, and trader event flags. |
| `overworld` | `Overworld` | Dimension data and `LimboEntities`. |
| `nether` | `Nether` | Dimension data and `LimboEntities`. |
| `theEnd` | `TheEnd` | Dimension data including `DragonFight`. |
| `portals` | `portals` | Portal records. |
| `schedulerWT` | `schedulerWT` | Wandering trader scheduler. |
| `scoreboard` | `scoreboard` | Scoreboard data. |
| `localPlayer` | `~local_player` | Local player entity. |
| `dimension0` | `dimension0` | Legacy Overworld structure data. |
| `mVillages` | `mVillages` | Old village info before 1.11. |
| `legacyVillages` | `villages` | Legacy village data. |

## Legacy

| Case | Raw key | Description |
|---|---|---|
| `flatworldlayers` | `game_flatworldlayers` | Flat world info before 1.5. This is now stored in `level.dat`. |

## Reading Notes

Fixed string keys can be identified by exact UTF-8 string matching.

`LevelChunkMetaDataDictionary` is a count followed by repeated hash/compound pairs, not a plain NBT record. See [NBT Key Summary](nbt-keys.md).

Additional documented NBT keys are `~local_player.Editor`, `dimension1`, `dimension2`, `BiomeIdsTable`, and `DimensionNameIdTable`. `poi_types` and the `poi.<dimension>.regions` and `poi.<dimension>.regions.<x>.<z>` families are custom binary, and `LevelSpawnWasFixed` / `DedicatedServerForcedCorruption` are documented as UTF-8. These additional formats were not observed in the local corpus.
