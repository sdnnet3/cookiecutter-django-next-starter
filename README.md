# Django + Next.js Cookiecutter

Generate an independent local project with Django 5.2 LTS, Unfold admin, Next.js 16, Tailwind CSS 4, TypeScript, React 19 and PostgreSQL 17. Docker Compose manages the three services. The template includes project checks, Dependabot, a health endpoint, and database backup and restore scripts.

[New base server and first website](edge/SERVER.md) · [Additional websites and recovery](edge/SITES.md)

## Start your first local project

This walkthrough runs on Ubuntu or Ubuntu in WSL. It creates a local website with its own PostgreSQL database. You can use it without a domain, server or deployment key.

### 1. Check access and tools

Install Git, curl, Docker Engine and the Docker Compose plugin. Start Docker and run these commands in the Ubuntu terminal.

```bash
git --version
docker info >/dev/null
docker compose version
curl --version
```

If Docker reports a connection or permission error, follow the [Ubuntu installation guide](https://docs.docker.com/engine/install/ubuntu/) and [Linux post-installation steps](https://docs.docker.com/engine/install/linux-postinstall/). The first run needs internet access to download images and packages. Use the Linux filesystem under your home directory in WSL.

### 2. Get the shared template

Clone once. If you already have the checkout, use the update command below instead.

```bash
mkdir -p ~/projects
cd ~/projects
git clone https://github.com/sdnnet3/cookiecutter-django-next-starter.git
```

To update an existing checkout, run `git -C ~/projects/cookiecutter-django-next-starter pull --ff-only`. Template updates leave previously generated projects independent.

### 3. Generate a project

Run the interactive generator from the directory where the project should appear. It runs Cookiecutter in Docker and creates a private .env with fresh credentials.

```bash
cd ~/projects
./cookiecutter-django-next-starter/create.sh
```

For the example below, enter these values. Press Enter to accept a default. Choose a unique slug because Docker uses it to identify the project and database volume.

| Prompt | Example | Meaning |
| --- | --- | --- |
| project_name | Studio Tools | Display name |
| project_slug | studio_tools | Folder and Compose project name |
| frontend_port | 3001 | Local website |
| backend_port | 8001 | Local Django admin and API |
| production_domain | example.invalid | Leave this placeholder for local development |

For a noninteractive run, use this **instead of** the interactive generator.

```bash
cd ~/projects
./cookiecutter-django-next-starter/create.sh --no-input \
  'project_name=Studio Tools' project_slug=studio_tools \
  frontend_port=3001 backend_port=8001
```

### 4. Start and verify

```bash
cd ~/projects/studio_tools
docker compose up -d --build --wait --wait-timeout 180
docker compose ps
curl -fsS http://localhost:8001/api/health/
```

Expect `{"status": "ok"}` from Django. Next.js installs packages on the first start. A running container can still be installing them. If the homepage is unavailable, run `docker compose logs -f frontend`, wait for **Ready**, press Ctrl+C to stop following logs and reload.

Open [the website](http://localhost:3001/) and look for **Studio Tools** and **Django and PostgreSQL connected**. To sign in at [Django admin](http://localhost:8001/admin/), create a local administrator and follow the prompts.

```bash
docker compose exec backend python manage.py createsuperuse
```

### 5. Work on the project

Edit the homepage in `frontend/app/page.tsx`. See the generated README for tests, backups and developer commands. Run `git init -b main` inside the new project when ready to start its own history. Keep .env and backups private.

Run `docker compose down` in the project folder to stop the services and keep the database. Restart with `docker compose up -d`. Adding `-v` to down deletes the project's database volume.

**If a port is busy**, check `docker ps` and choose two unused ports. For an existing project, change only the host-side ports in the generated compose.yaml and restart the stack. Update the browser URLs to match. **If cloning fails**, check the repository URL and your connection to GitHub.

## Hosting a website

- [Start a new server and first website](edge/SERVER.md)
- [Add a website to an existing shared proxy](edge/SITES.md)
- [Shared Nginx configuration and recovery](edge/README.md)

For deployment, each operator creates a private [server configuration](edge/SITES.md#private-operator-configuration) outside the checkout. Local project creation needs no server settings. The optional `new-site.sh --deploy` command creates a fresh starter and requires confirmation by typing the domain. For an existing site, use [release-site.sh for updates and rollback](edge/SITES.md#update-or-roll-back-an-existing-site).

## Maintaining the generator

Run `python3 tests/smoke.py` from this repository on Linux with Docker Compose. The test generates two disposable projects, validates fresh secrets, boots one stack, checks the admin and API, builds Next.js and restores a PostgreSQL dump in isolation. GitHub Actions runs this on pushes and pull requests. Generated projects have their own checks workflow.

Keep optional job queues out of the basic stack until a project has background tasks. Consider a separate Celery worker with Redis for jobs that need retries, and one scheduler for recurring work.

Shared Nginx is the production default. See [edge setup](edge/README.md). Run `bash tests/shared.sh` for a disposable two-site HTTPS test.
