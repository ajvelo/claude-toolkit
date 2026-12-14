---
name: clickhouse
description: Query a ClickHouse analytics warehouse read-only for debugging, investigations, and analytics
when_to_use: User asks to "query clickhouse", "check the data", or asks an analytics question that a ClickHouse warehouse answers.
argument-hint: "<query-description or SQL> [--staging]"
---

## ClickHouse Query Runner

**Arguments:** $ARGUMENTS

Read-only queries against ClickHouse with the stock `clickhouse client`.

## Connection

Configure via environment, one set per environment (never commit them):

```bash
clickhouse client --host "$CLICKHOUSE_HOST" --secure \
  --user "$CLICKHOUSE_USER" --password "$CLICKHOUSE_PASSWORD" \
  --format PrettyCompact --query "{SQL}"
```

Use `--format JSONEachRow` when you need to post-process. Keep a schema map
in `knowledge/clickhouse-reference.md` (project-owned): databases, key
tables, join columns, and which tables are replicated.

**Read-only must be enforced by the server, not by trust.** Use a user
whose profile sets `readonly` (1 or 2) and `allow_ddl = 0`, and check it once:

```sql
SELECT name, value FROM system.settings WHERE name IN ('readonly', 'allow_ddl')
```

If you wrap the client in a script, also allowlist the statement's leading
keyword (`SELECT`, `WITH`, `SHOW`, `DESCRIBE`, `EXPLAIN`, `EXISTS`) so a
chained or comment-hidden write fails locally with a clear message.

## Query rules — read before writing SQL

Breaking 1 or 2 gives **silently wrong numbers**, not an error.

1. **Deduplicate replicated tables.** CDC-replicated tables (Postgres/MySQL →
   `ReplacingMergeTree`) hold several versions of a row until merges run.
   Take the latest per key: `argMax(col, <version column>) … GROUP BY id`.
   **Avoid `FINAL`** on large tables — it full-scans and times out.
2. **Filter soft deletes.** CDC tools add a deleted flag; filter it in every
   query, plus any `deleted_at IS NULL` the source table carries. Check the
   flag's fill rate on unfamiliar tables before trusting it.
3. **Never guess a column.**
   `SELECT name, type FROM system.columns WHERE database = 'X' AND table = 'Y' ORDER BY position`.
   Staging can lack columns production has.
4. **Count distinct entities on fan-out models** — `uniqExact(id)`, not
   `count()`, wherever a row is per (entity, joined row).
5. **Filter by date or primary key first.** ClickHouse prunes by parts; that
   predicate is what keeps a query cheap. Name columns instead of `SELECT *`.
6. **Always `LIMIT`** while exploring (default 50); `LIMIT n BY key` for
   per-group samples.

### Latest row per id

```sql
SELECT id, argMax(state, _version) AS state
FROM db.table
WHERE created_at >= now() - INTERVAL 7 DAY AND _is_deleted = 0
GROUP BY id
LIMIT 100
```

Replace `_version` / `_is_deleted` with your CDC tool's column names.

### Translating from Snowflake

`DATEADD(day, -30, CURRENT_TIMESTAMP())` → `now() - INTERVAL 30 DAY`;
`COUNT(DISTINCT x)` → `uniqExact(x)`; names go `database.table`, lower
snake case. Add the dedup and soft-delete filters that curated views
handled for you.

## Process

1. **Parse the request** — what data, which environment
2. **Check the schema reference**, then confirm columns via `system.columns`
3. **Build the query** — dedup, soft-delete filter, a date filter, a `LIMIT`
4. **Execute** read-only
5. **Present** a readable table plus analysis. State the denominator for any ratio.

## Safety rules

- **Read-only only** — no `INSERT`, `ALTER`, `DROP`, `TRUNCATE`, `OPTIMIZE`.
- **Never run account-level admin commands** (password resets, key rotation)
  from an agent session, even if your role allows them.
- **No PII in output** — show IDs and aggregates, redact emails, phones, names.
- **Don't hardcode environment-specific database names in committed code** —
  read them from config, or staging queries silently hit production names.
