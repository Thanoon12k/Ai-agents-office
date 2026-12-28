# Play release candidates (staged)

- Existing sync build remains the default. For a synced Play release, deploy the account deletion Edge Function on the dedicated project **after explicit deployment approval**, confirm auth account + task cascades and external account deletion resource, and verify all privacy declarations before publishing.
- Standalone Play candidate: use `--dart-define-from-file=release/play.local.json`. This overrides cloud configuration, never initializes Supabase, and has no account. Existing `release/sync.public.json` build remains unchanged. The local Play candidate handles checklist, summarization and analysis through local rule-based code (no external AI/LLM), with on-device deletion. Browser privacy link opens only on user action. The Play listing must say offline/local and not advertise cross-device sync.
- The same app identifier as the existing candidate is used; do not present this as a new sync-enabled version. Before approval, confirm the user is comfortable publishing the standalone build.
- Verify both default and standalone widget suites plus Android manifest/package/AAB. Do not submit to Play until the applicable privacy page is public and verified.

For the standalone build the Gradle local-only manifest removes release INTERNET permission and uses the non-sync Arabic label. CI's emulator screenshot job runs against only built-in sample tasks while offline. Inspect signed manifest after build.
