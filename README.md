# QB Automate

Scripts for operating an existing n8n lead-discovery and WhatsApp verification project.

The `lead-finder/` directory contains project instructions, working context, lead inspection, Google Places integration, and discovery validation scripts. Shared n8n helpers live in `lead-finder/commonsh/`.

## Setup

1. Copy `lead-finder/.env.example` to `lead-finder/.env` and fill in your own configuration.
2. Set `STUDIO_SERVER_KEY` to the local PuTTY private-key path and `STUDIO_SERVER_HOSTKEY` to the verified server fingerprint.
3. Read `lead-finder/AGENTS.md` and `lead-finder/CHAT_HISTORY.md` before operating the existing workflows.

The shell scripts run on the Linux server through PuTTY `plink -m`. They require the existing n8n and PostgreSQL containers, schema, and workflow IDs; they are not a standalone n8n installer. Scripts requiring API credentials receive JSON through standard input. Keep credentials out of shell command arguments and output.

`test-finder.sh` makes real discovery and AI requests. Integration and bridge scripts can modify remote workflows; check the saved project state before running migrations again. Google Places usage is billed separately from the workflow's legacy credit counter.

Local `.env` files and private keys are excluded from Git. WhatsApp sending is currently disabled; discovery does not establish recipient consent.
