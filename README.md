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

## Lead viewer

Open https://n8n.rezzentech.com/webhook/quick-business-leads to review, filter, and export leads. The page and CSV endpoint require HTTP Basic authentication; this installation's login is saved in the ignored local file lead-finder/.lead-viewer-access.json.

The viewer reads the latest 2,000 non-test prospects for the configured business. Select records to download a CSV for your sales team. Messaging and Quick Business integration will be implemented separately.

Source: lead-finder/render-leads.js. Deployment helper: lead-finder/deploy-lead-viewer.sh (requires the API key, base_url, and renderer string as JSON on stdin). The helper refuses to create a second viewer; update the existing workflow for later changes.

## Overview video card

The sales-agent overview video now links to https://youtu.be/5n_vvwSCzWY. The public preview is https://n8n.rezzentech.com/webhook/quick-business-overview.

The supplied JPEG is in lead-finder/assets/quick-business-overview.jpg; title, description, and URLs are in lead-finder/video-card.json. When a sales-agent reply includes this video, the sender uses an image message with a title/description caption and the clickable video link. Other replies remain plain text.

lead-finder/update-video-card.sh performed the backed-up migration; do not rerun it after success. Neither the inactive test agent nor the separate outreach sender was enabled. WhatsApp device rendering has not been tested with an actual send.
