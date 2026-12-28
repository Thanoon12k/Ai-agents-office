# Agent Office sync schema

The private web Site and Android app use the same Supabase Auth user and the same task table. Use a dedicated Supabase project. No live project has been migrated by this draft.

- Apply the migration to the intended Supabase project with explicit authenticated access; no anonymous rows. Do not use a service-role key in either client.
- The primary key is `(user_id,id)`. Clients insert only their own task payload and compare the last `updated_at` value when changing it. The server stamps revisions, exposes only that account's rows and prevents renaming an owner or resurrecting a tombstone.
- A tombstone clears task content while keeping ID and time so slow clients cannot revive it. For production, define authenticated session expiry, backup/retention and tombstone cleanup after all conflicting clients have expired.
- Auth store, RLS and API are separate. Before shipping, verify policy behavior via the real Supabase API with two test accounts on the selected environment, then verify same-account website ⇄ Android tasks end to end and delete test data. Until then this is a tested schema draft, not a live deployment.
- Local policy test (uses PGlite with synthetic `auth.uid()`): from `supabase/tests`, run `npm ci && npm test`. It covers anonymous denial, account isolation, immutable owner, stale revision rejection and tombstones. On production Supabase verify with the official Security Advisor as well.

## Deletion (staged, not deployed)
Deploy `delete-agent-office-account` only to the dedicated Agent Office project (JWT verification enabled). Test with synthetic users in a nonproduction project: own account and all task rows/tombstones disappear, another account remains, old token access cannot recreate data, local session clears. Do not submit synced Play build until the endpoint and external deletion resource are verified live. No live project changes made.
