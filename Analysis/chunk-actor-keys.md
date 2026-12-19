# Actorprefix Keys

## Key

```txt
actorprefix<actor-storage-key>
```

## Value

Normally one little-endian NBT Compound representing one actor. The 8-byte storage key is the raw lookup key from `digp`, not an integer serialization of the NBT `UniqueID`.

In one audited server world, 66 values contained concatenated Compound roots. One sample contained four complete `minecraft:xp_orb` roots with no wrapper or count. This is an observation, not a documented storage contract; do not discard trailing roots on write.

Representative fields:

- `identifier`
- `UniqueID`
- `Pos`, `Rotation`, `Motion`
- Flags such as `IsBaby`, `OnGround`, and `Sitting`
- `definitions`
- `internalComponents.EntityStorageKeyComponent.StorageKey`

## Relationship With digp

Split the `digp` value into 8-byte actor storage keys. Prefix each storage key with `actorprefix` to fetch the actor NBT payload.
