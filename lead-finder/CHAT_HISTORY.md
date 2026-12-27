# Working context

Last updated: 2026-12-27 15:51 +06:00 (Asia/Dhaka)

## Objective and preferences

- Make existing n8n lead discovery and WhatsApp outreach automation work for Quick Business Software.
- User authorized investigating and fixing the lead finder after finding zero real leads.
- Maintain this single compact history file; follow AGENTS.md for updates every 10 minutes during active work and before handoff/compaction.
- Never record secrets or recipient personal data in notes or output.

## Access and configuration

- Project root: E:\laragon\www\qb-automate\lead-finder; PowerShell; timezone Asia/Dhaka.
- .env contains STUDIO_SERVER_HOST, STUDIO_SERVER_HOSTKEY, STUDIO_SERVER_KEY, N8N_BASE_URL, N8N_API_KEY, Google_MAPS_API_KEY. Values intentionally omitted.
- STUDIO_SERVER_KEY points to an existing PuTTY .ppk private key. plink.exe is installed and SSH works as root with the configured pinned host fingerprint.
- Public n8n API at https://n8n.rezzentech.com/ returned 403. Internal API works using the same API key over SSH, addressing the n8n container IP on port 5678.
- Containers: n8n-n8n-1, n8n-postgres-1, n8n-caddy-1. Database credentials are read internally from Docker inspection and never printed.
- Lead data is in PostgreSQL database universal_lead_engine; n8n metadata uses the configured POSTGRES_DB.

## Lead finder: fixed and tested

- Workflow: Universal AI Lead Finder V7 - Nationwide Automation; id dc7k6pisKuOZ2OLB.
- Root cause: workflow storage_approved=false and contact_storage_approved=false; business_profiles id=1 also had storage_approved=false. Scheduled executions ended successfully at Budget Summary without making discovery requests.
- Configured targeting: Quick Business Software, Bangladesh, 64 districts, 36 categories covering restaurants, retail, wholesale/distribution, and manufacturing.
- Enabled both workflow storage flags and business_profiles.storage_approved for business id=1. Changed only the lead finder and that business profile.
- Backed up original workflow on server: /root/qb-automate-backups/lead-finder-20261227T093749Z.json (mode 0600).
- Updated via supported internal n8n API PUT then POST activate. Publishing was verified again after the Google Places update; the older version identifier is superseded.
- Schedule remains every 30 minutes. Daily limits remain 5 search requests and legacy budget guard of 15 estimated search credits; failure limit 3. Now uses Google Places and AI qualification (see provider update below). The legacy credit counter is not Google billing.
- Executed one CLI discovery test, id 79580, successful at 2026-12-27 15:38 +06:00. Saved execution summary confirmed completed and prospects_saved=16, with both storage flags true.
- Database verification: 17 total prospects = 16 new Maps prospects (13 qualified, 3 discovered) plus the existing manual_test record. No contact details were printed.
- potential_leads remains at 1 consented manual-test record. Non-test WhatsApp selection still returns 0 because newly discovered prospects have no recorded consent.

## WhatsApp outreach state

- Workflow: Universal WhatsApp Outreach - Live Verification; id pYo1jwk45ZxPPrH9; active, scheduled every 15 minutes.
- Settings last inspected: live_enabled=false, verification_enabled=true, test_mode=false, daily_limit=20, start_hour=10, end_hour=23. Timezone setting not inspected.
- Send WhatsApp and related send/result nodes are disabled. Send WhatsApp is disconnected.
- Connected path selects consented leads, checks CRM, verifies WhatsApp registration, and stores screening/verification results.
- No WhatsApp settings changed or messages sent by this agent. Storage approval does not establish WhatsApp consent.

## Local helper files

- commonsh/inspect-n8n.sh: read-only WhatsApp workflow structure, flags, and execution statuses.
- inspect-leads.sh: read-only lead targeting, aggregate counts, and eligibility check.
- diagnose-finder.sh: read-only finder configuration and saved execution summaries; secret fields redacted.
- commonsh/n8n-api-bridge.sh: accepts API key through stdin, uses internal API; explicit enable_discovery_storage action backs up and publishes finder changes and enables business storage. Action expects original false flags; do not blindly rerun after it succeeded.
- test-finder.sh: executes ONE real discovery run with existing API credentials and limits. Output is filtered to aggregate fields; running it again may consume search/AI credits.

## Next actions and limits

- Lead discovery is working and published; no additional fix currently needed for discovery.
- If WhatsApp sending is requested next, inspect message template, consent ingestion, live path connections, duplicate prevention, and provider session before enabling it.
- Existing discovered prospects are product-fit candidates, not proof of buying interest or WhatsApp opt-in. Do not manufacture consent.
- No scheduled note updater was created. Notes are maintained during active agent work.

## Google Places provider update

- User added Google_MAPS_API_KEY and requested better leads. Verified Places API (New) works from the server: test returned 5 businesses, 5 phone numbers, 3 websites.
- Replaced Serper Discovery with Google Places Discovery in the same workflow. Uses Text Search (New), country/language targeting, phone, website, address, primary type, and business status fields. Permanently closed listings are excluded.
- Created encrypted n8n httpHeaderAuth credential named Google Places - Quick Business Software; key is sent through stdin and stored only in n8n credentials, never embedded in workflow code or notes.
- Original provider backup: /root/qb-automate-backups/before-google-places-20261227T094301Z.json (0600).
- Processes one page of up to 20 results per district/category query, then rotates through queued searches. max_pages_per_query=1; additional Google result pages are deliberately not requested. One outstanding Serper continuation was closed for the 30-day refresh interval; its prior saved prospects remain.
- Workflow is active and activeVersionId matches saved versionId after API publication.
- End-to-end Google test succeeded: 20 provider results, 15 classified qualified, 19 prospects saved after deduplication, 0 excluded by CRM. Daily discovery request counter was 2 after this run (the standalone Google key test is not part of that counter).
- Phone/website fields use Google Enterprise billing tier. Five-search workflow daily cap is unchanged; standalone API tests are additional. Legacy estimated credit guard is not a Google cost measurement.
- Added check-google-places.sh for a small real API test and integrate-google-places.sh for the backed-up provider migration. Migration expects original Serper node; do not rerun after success.
- WhatsApp workflow and consent checks were not changed. No WhatsApp messages sent.

- Self-contained project root is now lead-finder/: .env, AGENTS.md, CHAT_HISTORY.md, five discovery scripts, and commonsh/ containing two shared scripts. Run local commands from this project root. All moved files were verified unchanged before updating documentation.




- Repository setup: origin is https://github.com/simonsraz/qb-automate.git; preserving existing master history (d71e7c8). Added README, ignore rules for secrets, LF shell-script attributes, and blank .env.example. Git requires per-command safe.directory due to sandbox ownership; no global exception added.
