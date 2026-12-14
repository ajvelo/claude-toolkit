# API Contract Patterns

Cross-boundary data serialization gotchas when one project calls another.
These apply whenever JSON crosses a language/runtime boundary.

## Naming convention mismatches

Different stacks pick different defaults. Wire up the translation at the
boundary DTO, not deep inside business logic.

| Layer                  | Typical convention | Example           |
|------------------------|--------------------|-------------------|
| Python (FastAPI)       | snake_case         | `user_id`         |
| Kotlin                 | camelCase          | `userId`          |
| Flutter / Dart         | camelCase          | `userId`          |
| TypeScript (JSON APIs) | camelCase          | `userId`          |
| Database (Postgres)    | snake_case         | `user_id`         |
| Kafka / event payloads | camelCase          | `userId`          |

## DTO patterns at the boundary

### Request flow (frontend → gateway → service)
```
Client model → JSON (camelCase) → Gateway DTO → Service DTO (whatever) → Service model
```

### Response flow (service → gateway → frontend)
```
Service model → Service response → Gateway DTO → JSON (camelCase) → Client model
```

Keep the mapping explicit at the *gateway* layer, not at the service. That
way the service owns its own convention, and the gateway normalises to
whatever the frontend expects.

### Jackson / Kotlin DTO annotations
- `@JsonProperty("snake_case_field")` when a property name differs between Kotlin and JSON
- `@JsonIgnoreProperties(ignoreUnknown = true)` on *all* DTOs — lets the service add fields without breaking clients
- `@JsonAnySetter` for dynamic / open-ended properties

### Pydantic (Python) DTO patterns
- Use `alias` + `populate_by_name=True` to accept either form
- `model_config = ConfigDict(extra="ignore")` on response models for forward-compat

## Common gotchas

- **Nullable mismatch** — the producer returns `null`/`None` for a field the
  consumer's type says is non-null; result: crash on deserialization. Treat
  every field as nullable until you control both ends.
- **Date formats** — stick to ISO 8601 UTC (`2026-01-15T10:30:00Z`). Avoid
  library-specific conventions (epoch millis, "pretty" formats).
- **Empty array vs object** — some languages serialize an empty associative
  collection as `{}` (Python, PHP), others as `[]`. Pick a shape at the DTO
  layer and don't let the producer's choice leak through.
- **Boolean strings** — some legacy JSON APIs return `"true"` / `"false"`.
  Coerce at the DTO layer.
- **Enum growth** — new enum values on the producer break strict-deserializing
  consumers. Either: make the client enum open (accept unknown → "other"),
  or bump a version and run both old + new.
- **Decimal precision** — monetary values must travel as strings. Floats lose
  precision across JSON boundaries silently.
- **64-bit ids** — a JVM `Long` id can exceed `Number.MAX_SAFE_INTEGER`.
  Parse ids as strings on the JS side (`z.coerce.string()`), never numbers.
- **The annotation decides the key, not the field name** — when writing a
  client schema from a Kotlin DTO, read `@JsonProperty`/`@JsonAlias`, not the
  property name. A mismatched key deserialises to `null` without an error;
  lock wire names with a producer-side serialisation test.
- **Null-omitting serializers** — a producer configured to drop nulls
  (`serialization-inclusion: non_null`) sends *no key* for a null field.
  Treat missing as null in the consumer.
- **Silent whitelists** — validated-input helpers (`validated()`, introspected
  filter DTOs, zod objects that strip unknown keys, schema `validateSearch`)
  drop undeclared fields and still return 200. When a new field or filter
  "does nothing", diff the sent names against the declared ones first.
- **Mappers that drop unmapped keys** — a hand-written request mapper that
  only forwards known fields loses every new one. Map both directions
  explicitly and test the new field end to end.
- **Unit changes between layers** — one layer may emit amounts in major
  units, another in minor. Carry the unit in the contract and convert at
  render, not in a cached fetcher.
- **Ids that differ per environment** (lookup-table rows) —
  never hardcode them; read them from config validated at boot.
- **`Period.between(a, b).days` (JVM) is the day-of-month component**, not
  total days. Use `ChronoUnit.DAYS.between(a, b)` for a day count.

## Authorization at a boundary

- **Resolve the authorization read before the resource read.** Running them
  in `Promise.all` lets whichever settles first win, so a caller who fails
  authz can get the resource's `404` instead of the `403` — leaking that the
  entity exists, non-deterministically.
- **Before relaxing a gateway guard because "the service authorizes it"**,
  check the service authorizes *every* path param it writes, not just the
  primary resource.
- **Don't widen a scope when moving a route.** A resource authorized by
  membership must not move under a parent-scoped path just to reuse that
  parent's guard; members without access to the parent get locked out.
- **A forwarded upstream `403` is indistinguishable from a misconfigured
  service token.** Don't hide UI on a bare 403; mirror the real permission
  client-side and surface unexpected 403s.
- **Error bodies can echo ids.** A global error handler that adds
  `context.path` to every error leaks the id you were refusing to confirm;
  answer such 404s explicitly.
- **Optional config that a feature needs** (e.g. a public base URL used to
  build links) fails as a silent `null`, not an error. Validate it at boot for the
  environments that use the feature.

## Adding a new endpoint across a boundary

1. Define the DTO in the calling layer matching the service's response
2. Use whatever per-language annotation maps snake_case ↔ camelCase
3. Mark unknown-field tolerance (`@JsonIgnoreProperties`, `extra="ignore"`, etc.)
4. Test round-trip with a sample payload the service actually returns
5. Mark every field nullable until proven otherwise
6. Document what happens when the producer adds/removes fields — forward
   compatibility is a contract, not an afterthought
