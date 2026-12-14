# PostHog Tracking Patterns

Conventions for PostHog feature flags and analytics events, applicable to
any project that integrates with PostHog.

---

## Feature flags

### Adding a new flag (generic workflow)

1. Add the flag key to your project's central flag list (e.g. a JSON file
   consumed by code generation, or a constants module)
2. Regenerate / update any typed wrappers so the flag is referenceable by
   constant instead of string literal
3. Register in DI / context if the flag needs runtime checking

### Flag naming convention

```
{scope}.{snake_case_name}
```

Prefixing by scope keeps flags grouped in the PostHog UI and makes it
obvious which team or surface owns a flag.

| Example prefix | Scope                                       |
|----------------|---------------------------------------------|
| `web.`         | Web frontend features                       |
| `mobile.`      | Mobile app features                         |
| `api.`         | Server-side / API features                  |
| `billing.`     | Billing / payment features                  |
| `auth.`        | Authentication and identity features        |

### Flag File

`config/flags.json` — flat JSON array of flag names. Generate typed accessors from it instead of using string literals in code.

---

## Analytics Events

- **Wrap the SDK in one tracking interface** so features never call the vendor SDK
  directly; tests can then assert on a fake.
- **One analytics class per feature**, with one method per event. Document each
  method with why the event exists and what triggers it.
- **Event names**: `snake_case`, `{feature}_{action}` (e.g. `invite_link_copied`).
  Enforce the format in the wrapper so a typo fails in development.
- **Version event schemas**: send a version property and bump it when the
  properties change, so old and new shapes can be told apart.
- **Properties**: `snake_case` keys, primitive values, no nested objects; define
  the keys as constants next to the event.

---

## Wiring a New Feature's Analytics

1. Create one analytics class per feature, next to the feature's UI code
2. Document each tracking method: what triggers it and why it exists
3. Register it in DI and inject it where tracking happens
4. Track after the action succeeds, not before

---

## PostHog MCP Integration

Use the `/posthog` skill to:
- List and inspect feature flags
- Check experiment results
- Query analytics data
- Search for error tracking events

---

## API and CLI quirks

- **HogQL uses the project's time zone** for a bare `toDateTime('2026-01-01 12:00:00')`.
  Always pass the zone: `toDateTime('<iso>', 'UTC')`. On a project set to a
  non-UTC zone, a short post-deploy window otherwise starts hours off and counts the wrong events.
- **Creating an insight through the API rejects the legacy `filters` format**
  (403 "legacy filters not available"). Send a `query` instead:
  `{kind:"InsightVizNode", source:{kind:"TrendsQuery"|"FunnelsQuery", series:[{kind:"EventsNode", event, math}], breakdownFilter:{breakdowns:[{property, type:"event"}]}, dateRange}}`.
  `insight-update` needs the same full shape.
- **`posthog-cli` advertises `query.tableSettings.showTotalRow`, but the API
  rejects it** with 400 `parse_error` (`extra_forbidden`) for true and false.
  Omit it. A `--dry-run` pass doesn't prove the update applies.
- **Detect a failed call by exit status or `parse_error`, not `grep -i error`** —
  success echoes the query back, and event names like `*_error_shown` match.
- **`dashboard-reorder-tiles` takes dashboard-tile ids, not insight ids**
  (`layout=preserve` keeps sizes).
- **For `execute-sql`, write the query JSON to a file and pass `"$(cat q.json)"`**;
  inline quote-escaping breaks.
- **Event properties can be null on ~every row** even when the schema says
  otherwise. Check fill rate before breaking down by a property, and remember
  `$geoip_*` reflects the request IP, not where the customer is.
- **Server-side paths fire no client events**, so product analytics undercounts
  what the database holds. Use it for shares, not totals.
