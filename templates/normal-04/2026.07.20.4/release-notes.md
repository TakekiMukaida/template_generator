# normal-04 2026.07.20.4 immutable source candidate

Status: `SOURCE_RECEIVED / DEV_VM_VALIDATION_PENDING`

- Supersedes `2026.07.20.3` without modifying it.
- Keeps `base_templete.ai` byte-identical to `2026.07.20.3` at SHA-256 `4ee7504a1b70669aac0387750eccab376b6b7768caf1ca4c32e64bcb8aff0a1e`.
- Declares the four authored embedded raster photo slots through the generic `exact-named-slots-v1` contract.
- Requires exact unique object names for `img_living`, `img_kitchen`, `img_bathroom`, and `img_powderroom`; count mismatch, missing objects, duplicate objects, unknown source kinds, and non-exact rules are hard errors.
- Preserves all dynamic equipment, `pipe_update`, property-version, text, plan, debug, and cleanup structures from `2026.07.20.3`.
- Does not activate a DEV or PROD template row. Runtime, Worker, API E2E, VM fixtures, cleanup, and 300 dpi visual gates must pass before release readiness is declared.
