# Flickerz Nest deployment notes

## 1. Enable private member messaging
1. Open the Supabase project used by Flickerz Nest.
2. Go to SQL Editor, create a new query, paste `supabase/private-support-inbox.sql`, and run it.
3. Deploy the website. Members can open **My account → Private messages**. Admins can open **Private inbox** from the control room quick actions.
4. Test with a normal member account and your admin account in separate browsers/devices. Send a message in both directions and confirm a second member cannot read the thread.

The migration uses the existing `public.is_admin()` helper and RLS. Do not disable RLS.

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
