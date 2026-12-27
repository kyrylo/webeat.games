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
   registered callback (e.g. `http://localhost:3000/`, not `127.0.0.1`) and choose
   **Continue with Discord**.

Sign-in is hidden if the settings are missing or invalid. It requests only
Discord’s `identify` scope: no email, site password, bot installation, or Discord
server membership is required. The account stores the Discord user ID, not
provider tokens or profile details. Sign-out ends the We Beat Games session only.

Rails filters the authorization code and state from its request logs. Private
proxy access logs can still retain the callback query, including the short-lived,
one-time code and state. Restrict access to those logs and avoid forwarding raw
callback queries. Check any edge logs, exports, or other destinations separately;
Rails filtering does not cover them.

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
