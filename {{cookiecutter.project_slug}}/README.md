# {{ cookiecutter.project_name }}

Local development in Ubuntu WSL 2 with Docker Engine and Compose. Next.js serves the starter page. Its server checks Django and PostgreSQL 17 through the Compose network. No customer data or production configuration is required.

## First run

From the project root, initialize local secrets. Keep .env private. The script preserves existing values. Keep the database passwords paired with the volume, since the initialization script runs only on an empty volume.

```bash
python3 scripts/init-env.py
docker compose up -d --build
```

Open [{{ cookiecutter.project_name }}](http://localhost:{{ cookiecutter.frontend_port }}), [health check](http://localhost:{{ cookiecutter.backend_port }}/api/health/) or [Django admin](http://localhost:{{ cookiecutter.backend_port }}/admin/). The first start installs frontend dependencies and applies Django migrations. To create a local admin, run `docker compose exec backend python manage.py createsuperuser` interactively.

## Daily use

- Start with `docker compose up -d` and inspect logs with `docker compose logs -f`.
- Stop with `docker compose down`. The database stays in `{{ cookiecutter.project_slug }}_postgres_data`. Adding `-v` deletes that volume. PostgreSQL is internal to Compose. Django connects as the local app_db role, which can create disposable test databases.
- Rebuild after changing Python requirements. After changing the npm lockfile, run `docker compose run --rm --no-deps frontend npm ci` and restart the frontend.
- The development setup uses localhost ports, debug mode and a WSL user with UID 1000. Keep it local.

## Checks

```bash
docker compose exec backend python manage.py test
docker compose exec frontend npm run lint
docker compose exec frontend npm run typecheck
docker compose exec frontend npm run build
```

## Administration and settings

Django Unfold styles the built-in user, password and group forms. Use the theme menu for system, light or dark. Django permissions still govern access. Use the interactive createsuperuser command above to choose private credentials. Tests use a separate database.

The shared settings live in config.settings. manage.py defaults to config.development. For a production settings check, run the command below with a placeholder host. WSGI and ASGI default to config.production outside manage.py.

```bash
docker compose exec -e DJANGO_ALLOWED_HOSTS=example.invalid backend python manage.py check --deploy --settings=config.production
```

This is a development Compose file. Before deployment, configure the real hosts, independent production secrets, HTTPS, proxy handling, static assets, production servers and off-machine backups. Review HSTS after validating HTTPS. Until then the deployment check reports security.W004.

## Backup and automation

Run `./scripts/backup.sh` from Ubuntu with the db service running. It creates a custom-format PostgreSQL dump in `backups/` and reads it back with pg_restore. Dumps are private and Git-ignored. To verify a full restore into a fresh temporary database, run `./scripts/check-restore.sh backups/FILE.dump`. These copies share the development machine. Test restoration into a separate database before any recovery.

The GitHub workflow tests Django and checks the frontend on pushes and pull requests. Dependabot is configured for monthly review of Python, npm and Actions updates. Neither configuration deploys or auto-merges.

## Development and release conventions

Work on a focused branch. Review migrations and the Git diff, run the checks above, then use a pull request for review. Keep credentials, database contents and customer data local. Change the public ports in Compose and the matching admin and website links together.

Before a release, obtain approval for the target environment and commit. Build production images with a production application server, configure HTTPS and static assets, and run Django deployment checks with production settings. Keep PostgreSQL private. Use a separate runtime role without database creation privileges. Back up the target database and verify restoration before applying migrations. Record the previous image versions and a migration rollback plan. Verify the health check, frontend and admin after release. Neither included workflow deploys the application.

## Styling

Use Tailwind CSS 4 utilities in Next.js components. Edit the theme and shared styles in `frontend/app/globals.css`. The Turbopack loader is configured in `frontend/next.config.ts`. Django Unfold styles the admin separately.

Optional production setup is documented in [deploy/README.md](deploy/README.md).
