# 0x35 BiomeState

## Key

```txt
[chunkX][chunkZ][dimension?][0x35]
```

## Value

Not NBT. Observed values match one of two binary layouts:

- Older: an unsigned byte count, then pairs of one-byte biome IDs and one-byte states.
- Newer: a little-endian `UInt16` count, then pairs of little-endian `UInt16` biome IDs and one-byte states.

The exact meaning of the state byte is not confirmed. Preserve the raw value when editing unrelated data. The per-block biome map in modern chunks is stored separately in `0x2B Data3D`.
