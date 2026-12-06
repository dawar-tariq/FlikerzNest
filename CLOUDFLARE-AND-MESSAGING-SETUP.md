# Flickerz Nest deployment notes

## 1. Enable customer support tickets
1. Open the Supabase project used by Flickerz Nest.
2. Go to SQL Editor, create a new query, paste the complete contents of `supabase/customer-support-tickets.sql`, and run it.
3. The migration preserves the old `support_messages` table but the website no longer uses it. Do not drop it as part of this migration.
4. Deploy the website after merging the support-ticket changes.
5. Test with two sessions: one normal member and one admin. The member should create a ticket and see its status; the admin should reply from Support tickets, Reports, or the Members panel; the member should receive an in-site support notification.
6. Existing and future broken-stream reports are migrated/linked to individual support tickets. Replies are scoped to the individual report owner.

The migration uses the existing `public.is_admin()` helper and row-level security. Do not disable RLS. Members can create tickets and read their own ticket/replies; only admins can post official replies or change ticket status.

## 2. Deploy the TMDB Cloudflare Worker
1. Open https://dash.cloudflare.com/ → Workers & Pages → Create → Create Worker. Name it `flickerz-tmdb`.
2. Open `worker/tmdb-proxy.js` in this repository, copy its complete contents into the Worker editor, and deploy.
3. In Worker Settings → Variables and Secrets, add a **Secret** named `TMDB_KEY` containing your TMDB API key. Add a **Text** variable `ALLOWED_ORIGINS` with value `https://flickerz.dpdns.org,https://flikerz-nest.vercel.app`.
4. Deploy again and open the Worker URL plus `/health`. It should return JSON with `ok: true` and `keyConfigured: true`.
5. Copy the Worker URL (without `/health`) and add it as `tmdbProxy` in the `OWNER` object near the top of `index.html`. Then remove the public `tmdbKey` value (set it to an empty string) and deploy the website.
6. Verify the homepage, search, title details, season/episode selection, and admin TMDB status. Rotate/regenerate the old TMDB key after the Worker is working; update the Worker secret with the new key.

**Important:** The Worker is already in this repository, but it is not live until you deploy it and configure its secret. The frontend is not switched to a made-up Worker URL. Keep the existing direct key until the Worker is confirmed live, then remove it promptly.

## 3. What is not automated
The GitHub connection can commit repository files, but it cannot create Cloudflare resources, add secrets to your Cloudflare account, or run SQL in your Supabase project. Those are account-owner actions.
