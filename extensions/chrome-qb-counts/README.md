# QB Today Counts

Install in Chrome:

1. Open `chrome://extensions`.
2. Enable **Developer mode**.
3. Click **Load unpacked** and select `E:\laragon\www\qb-automate\extensions\chrome-qb-counts`.
4. Open Chrome's Extensions menu (puzzle icon) and pin **QB Today Counts**.

The toolbar badge shows the combined total of today's sent emails and WhatsApp messages. Click it for separate totals and dashboard links. Counts use the existing dashboard queries and Bangladesh day boundary; Chrome checks every two minutes while running and awake. After sleep, use Refresh for an immediate update.

No password is included or saved by the extension. It attempts to reuse Chrome's existing HTTP Basic login for the dashboard. Authentication reuse depends on Chrome's authentication cache and profile; persistent or daily automatic login is not guaranteed. If the badge shows `!`, open both dashboard links, sign in if prompted, and click Refresh. Chrome may ask again after restarting or clearing browsing data. This extension cannot sign in to n8n itself or send messages.

The extension stores only counts, timestamps and connection errors locally. Host access is restricted to `https://n8n.rezzentech.com/*`. No third-party services are used.
