# Dela notan

A small Swedish web page for splitting receipts between three couples on a trip to
the UK. Photograph a receipt, each couple marks the rows it should pay, and the page
shows who owes whom in pounds and Swedish kronor.

## How it is put together

| Part | Where | What it does |
| --- | --- | --- |
| `index.html`, `config.js`, `vendor/` | GitHub Pages | The page itself. Static files, no secrets. |
| `supabase/schema.sql` | Supabase database | Receipts, exchange rates, access rules, private photo storage. |
| `supabase/functions/scan/index.ts` | Supabase Edge Function | Reads a receipt photo with the Claude API. Holds the API key. |

## Where the keys are

- **Claude API key (`sk-ant-...`)**: only in Supabase, as the Edge Function secret
  `ANTHROPIC_API_KEY`. It is not in this repository, not in the page, and the page
  never receives it. The function sends it to `api.anthropic.com` and nowhere else.
- **Supabase URL and publishable key** in `config.js`: public by design. They only say
  which project the page talks to. Without the family login they open nothing.
- Never commit the Claude API key or a Supabase `secret` / `service_role` key.

What protects the data and the API key:

1. Every table and the photo bucket are closed to visitors who are not signed in.
2. A signed-in login must also be on the `family` list, which only the project owner
   can change (SQL Editor). A stranger who signs up gets nothing.
3. The scan function has a fixed prompt, accepts only family logins, and stops after
   60 scans per 24 hours (`SCAN_DAILY_LIMIT`).

## Setup from scratch

1. Create a Supabase project.
2. Authentication > Users > Add user: create the shared family login (an e-mail and a
   code of at least 8 characters, "Auto Confirm User" on).
3. SQL Editor: run `supabase/schema.sql`. Its last line puts the login on the family list.
4. Edge Functions: deploy `supabase/functions/scan` with "Verify JWT" off (the function
   checks the login itself). Under Secrets, add `ANTHROPIC_API_KEY`.
   Optional secrets: `ANTHROPIC_MODEL` (default `claude-sonnet-5-5`), `SCAN_DAILY_LIMIT`.
5. Put the project URL and publishable key in `config.js`.
6. GitHub > Settings > Pages: deploy from the `main` branch, root folder.

Recommended: in Authentication settings, turn off "Allow new users to sign up", and in
the Claude Console give the API key its own workspace with a monthly spend limit.

## Changing the couples

The three couples are the `COUPLES` list near the top of the script in `index.html`.
