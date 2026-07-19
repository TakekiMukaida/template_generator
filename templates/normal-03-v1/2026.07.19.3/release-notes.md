# normal-03-v1 2026.07.19.3

This immutable bundle is rebuilt from the `templete_generator` source asset. Version
`2026.07.19.2` is retained unchanged and is used only as the before-reference.

## Template-side corrections

- `room_size`: the authored logical guide ended before the transformed `㎡` suffix.
  Its right edge is extended by 10.803 pt, including a 0.5 pt safety margin; the
  22.506 pt source typography is unchanged.
- `point2` / `point3`: both use the generic `point_pair` shared-font group, a common
  135 x 16 pt fit region, 0.25 pt steps, and matching -50 tracking source runs.
- `railway` / `line`: both use the generic `route_pair` shared-font group, the same
  6.432 pt source size and 0.25 pt steps, with explicit 48 pt and 26 pt fit regions.
- `station_name`: the template source remains 12.865 pt; tracking is reduced from
  300 to 100, a 67 pt safe display region prevents unnecessary shrinkage, and the
  authored validation guide extends 2 pt to the left for the representative wide name.
- `detail`: the source remains 7 pt, manual leading is reduced from 10 to 8 pt, and
  the generic top-level fit override is fixed to the authored 485 x 47 pt logical
  region. The 4.5 pt minimum remains only a safety floor; it is not raised to mask
  overset text.
- `price`: `SourceHanSansJP-Normal` (exported with invalid PDF weight 350) is replaced
  by the already-used `KozGoPro-Regular`, eliminating Poppler's font-weight warning.
- The two embedded rasters in the fixed kids-support advertisement are renamed to
  `fixed_kids_support_badge` and `fixed_kids_support_photo` and classified by
  `fixed_raster_contract.json`. They are fixed decoration, not replacement targets.

## Preserved contracts

- 17 canonical named TextFrames plus the vector `property_version` contract.
- Independent `is_it_done` TextFrame and current residential transport compatibility.
- Four named photo targets and one explicit `plan` slot.
- `embedded_library_slots_v1` equipment library, named slots, fixed group regions,
  7-item compact layout, and library/slot cleanup.
- Property-version RENOVATION / REFORM outline library and cleanup.

No residential-flyer API, Worker, DB, Blob, DEV, PROD, or shared runtime source is
changed by this release.

## Final validation

- Gate 1 passes with 18 canonical contracts: 17 one-to-one TextFrames and one
  vector property-version contract. All four photo targets, the explicit plan
  slot, and all three equipment contract layers are present.
- The 118 / 265 / 294 / 335-character detail fixtures render at 7 / 7 / 6.9 /
  6.9 pt with 8 pt leading. Their actual PDF wrapping is 2 / 4 / 4 / 5 lines;
  every string is fully rendered, `fits=true`, and overflow is zero.
- The DEV fixture renders `room_size` at 22.506 pt, both route fields at 6.432 pt,
  both point fields at 9.434 pt, and `station_name` at 12.865 pt. All validations
  pass with zero overflow.
- Equipment fixtures pass as source-reference 12, normal 8, long-text-empty 3,
  empty 0, and the seven-item layout 13. Library and slot cleanup passes in all
  cases.
- Property-version RENOVATION, REFORM, and empty cases pass. Library, slot,
  source-reference, variant, and slot-guide cleanup is complete in every case.
- Final runtime, audit, exporter, and Poppler stderr logs are empty. The known
  `Invalid Font Weight` warning remains only in the immutable `.2` baseline
  evidence; it is absent from every `.3` PDF render.
- The unchanged source photo/plan/property region, fixed advertisement, and
  runtime equipment region are within the recorded raster tolerance. All
  intentional typography differences have before/after, 50% overlay, and
  absolute-diff evidence.

Full intermediate AI/PDF files and failed launcher attempts are preserved with
SHA-256 indexes outside the immutable bundle at:

`/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/output/normal-03-v1-2026.07.19.3/raw-evidence`
