# webeat.games

A Rails app with SQLite, Hotwire via import maps, and plain CSS. The root serves
the We Beat Games homepage; `/up` is the health check.

## Development

Use the Ruby version in `.ruby-version`, then run:

```sh
bin/setup --skip-server
bin/rails test
bin/rails server --binding 127.0.0.1 --port 3000
```

Open <http://localhost:3000/> to preview the homepage locally.

To regenerate the homepage share image, run `python3 script/render-social-image.py`
with Python FontTools (the `woff` extra), librsvg (`rsvg-convert`), and ImageMagick
installed. The renderer uses only the artwork and fonts checked into this repo.

## Discord sign-in

1. In the [Discord Developer Portal](https://discord.com/developers/applications),
   open your application’s **OAuth2** settings and add the exact callback URL to
   **Redirects**. Use `https://webeat.games/auth/discord/callback` in production
   or `http://localhost:3000/auth/discord/callback` for local development.
2. Set these environment variables for the Rails process:
   - `DISCORD_CLIENT_ID`: the OAuth2 Client ID from the portal.
   - `DISCORD_CLIENT_SECRET`: the OAuth2 Client Secret from the portal. Supply it
     through your secret manager (Kamal `env.secret`), never through source control.
   - `DISCORD_REDIRECT_URI`: the exact callback URL registered above. In production
     it must use HTTPS on `APP_HOST` (e.g. `webeat.games`) with the default HTTPS port.
3. Run `bin/rails db:migrate` and restart Rails. In production, the container
   entrypoint prepares the database on startup. Open the same origin as the
   registered callback (e.g. `http://localhost:3000/session/new`, not `127.0.0.1`)
   and choose **Continue with Discord**.

The header **Sign in** link is always shown when signed out. Local development
always shows **Continue with Discord** on `/session/new`, even if the settings
are missing; clicking it then shows a configuration error. Production hides the
Discord button if the settings are missing or invalid. Sign-in
requests only Discord’s `identify` scope: no email, site password, bot
installation, or Discord server membership is required. The account stores the
Discord user ID, not provider tokens or profile details. After the first
sign-in, onboarding walks through mobile-friendly screens: welcome, nickname,
optional gender, optional country, then YouTube. Optional fields stay blank
unless the player enters them. Sign-out ends the We Beat Games session only.

## Google sign-in

Google sign-in uses the Basecamp `google_sign_in` gem, the same approach as
[weuserails.com](https://github.com/kyrylo/weuserails.com). It is a separate
sign-in option from Discord and does not connect YouTube.

1. In [Google Auth Platform / Credentials](https://console.developers.google.com/apis/credentials),
   create a **Web application** OAuth client for sign-in. Do not add YouTube
   scopes to this client.
2. Under **Authorized redirect URIs**, add the gem callback exactly:
   - Production: `https://webeat.games/google_sign_in/callback`
   - Local: `http://localhost:3000/google_sign_in/callback`
3. Set these environment variables for the Rails process:
   - `GOOGLE_SIGN_IN_CLIENT_ID`: the OAuth client ID.
   - `GOOGLE_SIGN_IN_CLIENT_SECRET`: the OAuth client secret. Supply it through
     Kamal `env.secret`, never through source control.
4. Keep YouTube linking on its own `YOUTUBE_CLIENT_ID`, `YOUTUBE_CLIENT_SECRET`,
   and `YOUTUBE_REDIRECT_URI` (`https://webeat.games/auth/youtube/callback`).
   Connecting a channel still happens only after sign-in and a nickname. Onboarding
   offers **Connect YouTube** or **Skip for now**. Skipping makes a viewer, who can
   connect later from Account.
5. Run `bin/rails db:migrate` and restart Rails. Open
   `http://localhost:3000/session/new` and choose **Continue with Google**.

The account stores the Google user ID (`sub`), not the Google email, profile, or
tokens. The nickname is typed during onboarding and is not copied from Google. Local development always shows **Continue with Google** on `/session/new`,
even if the settings are missing; clicking it then shows a configuration error.
Production hides the Google button if the settings are missing or invalid. The
header **Sign in** link still appears when signed out.

Rails filters the authorization code and state from its request logs. Private
proxy access logs can still retain the callback query, including the short-lived,
one-time code and state. Restrict access to those logs and avoid forwarding raw
callback queries. Check any edge logs, exports, or other destinations separately;
Rails filtering does not cover them.

## Optional YouTube channel linking

Set `YOUTUBE_CLIENT_ID`, `YOUTUBE_CLIENT_SECRET`, and `YOUTUBE_REDIRECT_URI` for
Rails. Optionally set `YOUTUBE_PRIVACY_CONTACT` to a public, monitored email
address; `/privacy` always lists the Discord community as the contact. Supply
the client secret via private Kamal `env.secret`. The exact Web application
OAuth redirect URI is `https://webeat.games/auth/youtube/callback` in production
and `http://localhost:3000/auth/youtube/callback` in local testing. Use a
separate Google Cloud OAuth client from Google sign-in, enable **YouTube Data
API v3**, and declare only `https://www.googleapis.com/auth/youtube.readonly`.
No JavaScript origin or API key is required. Add testers under **Audience** for
the test project.

Before public enablement, have the launch owner review the `/privacy` and `/terms`
copy, verify `webeat.games` in Search Console, and complete Google
Auth Platform branding and sensitive-scope verification. Supply a scope
justification and an unlisted English video of consent and the link flow.

Run `bin/rails db:migrate` and schedule `bin/rails youtube:maintain` **hourly**
before enabling the feature. Run it against the same Rails container and SQLite
volume (for example, from the existing host scheduler using
`bin/kamal app exec --reuse --primary 'bin/rails youtube:maintain'`, with overlapping runs
disabled). Monitor nonzero exits. This checks links daily, expires unchecked
channel IDs after 29 days, clears abandoned confirmations, and retries Google
revocation. Keep `SECRET_KEY_BASE` stable; it protects stored refresh tokens.
Access tokens are not stored. See the [YouTube Developer Policies](https://developers.google.com/youtube/terms/developer-policies)
for the separate requirements on authorization revocation and API data retention.
Keep the database and backups private and account for deletion in backup
retention/restores. Exclude raw YouTube callback queries from proxy log exports,
as with the Discord callback above.

## Production

Build the image with `docker build -t webeat-games .`. It runs Rails as a
non-root user and prepares the SQLite database on startup.

Kamal reads the private `config/deploy.yml` and `.kamal/secrets` files. Keep them
out of Git and restrict both to the deployment operator. Use an app-specific
named volume mounted at `/rails/storage` so SQLite survives container
replacement. Supply a persistent `SECRET_KEY_BASE` through Kamal secrets and
set `APP_HOST` to the public hostname. Route only that hostname through
Kamal Proxy with HTTPS enabled, targeting port 3000 and checking `/up`.

Before deploying, verify that DNS points to the intended host and that the SSH
account can use Docker. On a shared host, verify the existing proxy is
compatible and the hostname is not already claimed by another app. For updates
with Docker and the proxy already running, use `bin/kamal redeploy`; do not
reboot or remove a shared proxy.
