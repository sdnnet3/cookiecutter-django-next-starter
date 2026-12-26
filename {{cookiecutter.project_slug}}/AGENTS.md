# {{ cookiecutter.project_name }}

- For Django design and review, consult relevant [Django Antipatterns](https://www.django-antipatterns.com/) examples. Check advice against the installed Django version, project conventions and official Django documentation.
- Inspect the project and Git status before changing files. Preserve existing work and keep unrelated changes out of commits.
- Work from the root with Docker Compose. Read README.md for setup. Use the backend service for Django and the frontend service for Next.js. Follow frontend/AGENTS.md for Next.js conventions.
- Use PostgreSQL, Django migrations and built-in permissions. Keep credentials in the local environment. Never print or commit .env contents, tokens or database dumps.
- Before database changes, back up existing data and review migrations. Do not delete persistent volumes or reset data without approval.
- Run relevant tests and report failures. For backend changes run docker compose exec backend python manage.py test and check for missing migrations. For frontend changes run lint, typecheck and build using the scripts in the README.
- Root Compose is for local development. Read deploy/README.md for production. Use the shared proxy and a unique Compose project. Get explicit approval before deploying.

## Frontend styles

Use Tailwind 4 utilities and the theme in `frontend/app/globals.css`. Keep complete class names visible to Tailwind. Use shared component styles for repeated patterns.
