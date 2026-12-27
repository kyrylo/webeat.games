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
compatible and the hostname is not already claimed. Use `bin/kamal deploy`
with Docker already provisioned; do not reboot or remove a shared proxy.
