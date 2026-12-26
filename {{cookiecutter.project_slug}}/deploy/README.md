# Production

Use a separate checkout on the target server. Set production_domain at generation time. Replace example.invalid throughout deploy/ before use. Point the domain and www to this host. Keep the production secrets out of Git.

From the project root:

```sh
python3 scripts/init-env.py --production
prod() { docker compose --env-file deploy/.env.production -f deploy/compose.yaml "$@"; }
prod up -d --wait db
prod build
prod run --rm backend python manage.py check
prod run --rm backend python manage.py migrate
prod run --rm backend python manage.py collectstatic --noinput
prod up -d backend web
```

Create the shared django-edge network once before starting the site. Follow edge/SERVER.md in the generator for a new server or edge/SITES.md for an existing proxy. Use the new-site.sh launcher only for a fresh project on its configured host. Schedule renewal once per server. The first database startup creates a dedicated app_db role without CREATEDB. Preserve volumes and verify a backup before later migrations. Check HTTPS, redirects, /api/health/ and admin. Login POST limits are 5 per minute for admin and 10 for projects using /api/auth/login. The proxy overwrites X-Forwarded-Proto. Keep Gunicorn on the shared Docker network with no published port. Keep PostgreSQL on the private network.

Production containers use json-file logging with three 10 MB files per container. Shared Nginx sets one hour of HSTS on both HTTPS hostnames. Check the homepage, API, static files, redirects and error responses through the proxy. Django's deployment check can flag W004 because Nginx owns HSTS.

For later updates or rollback on the configured shared host, use release-site.sh from the generator. Read edge/SITES.md there for the procedure. Commit the site changes before updating. Keep migrations compatible with the previous image pair. The release tool refreshes static files on both paths and leaves the database schema intact on rollback.
