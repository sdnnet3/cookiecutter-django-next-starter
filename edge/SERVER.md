# Start a new Ubuntu server and first website

Use a fresh Ubuntu LTS host and a new domain. For an existing host, follow [Add a website](SITES.md). The launcher with --deploy targets the operator’s private configuration.

## Prepare the host

1. Provision the host with an SSH key. Set up an administrative user, test a second SSH session, and keep recovery access. Apply Ubuntu updates. Install Python 3, Git, curl, OpenSSL and cron. Use a restricted SSH source and allow public HTTP and HTTPS. Keep PostgreSQL, Gunicorn and Next.js off public ports. [DigitalOcean firewall rules](https://docs.digitalocean.com/products/networking/firewalls/how-to/configure-rules/)
2. Install Docker Engine, Buildx and the Compose plugin from Docker's Ubuntu repository. Run the following as the deployment user. Docker group membership grants root-level privileges. [Ubuntu installation](https://docs.docker.com/engine/install/ubuntu/) · [Linux permissions](https://docs.docker.com/engine/install/linux-postinstall/)
3. Point the domain and www to the host. Check public DNS, including IPv6 if enabled. Check disk and memory for builds, database growth and backups. Start with a supported Ubuntu release and record the host, SSH key location, backup destination and renewal schedule.

```sh
docker version
docker compose version
docker buildx version
docker info >/dev/null
df -h /
free -h
docker network create django-edge
mkdir -p ~/sites
```

## Create the first site

From WSL, replace the example host, domain and email throughout. Use a fresh slug. Send only the shared proxy tools and generated application source. Create production credentials on the host.

```sh
cd ~/projects
fork=./cookiecutter-django-next-starter
host=operator@server.example.com
"$fork/new-site.sh" alpha alpha.example.com 'Alpha Studio' 3001 8001
ssh "$host" 'umask 077; mkdir -p ~/sites; mkdir ~/edge ~/sites/alpha'
tar -C "$fork/edge" -cf - configure.py add_site.py common.conf renew.sh | ssh "$host" 'tar -xf - -C ~/edge'
tar -C alpha --exclude='.env*' -cf - backend frontend deploy scripts/init-env.py | ssh "$host" 'tar -xf - -C ~/sites/alpha'
```

On the server, start the private application. The database initialization script creates the app role on the first start of an empty volume.

```sh
cd ~/sites/alpha
python3 scripts/init-env.py --production
prod() { docker compose --env-file deploy/.env.production -f deploy/compose.yaml "$@"; }
prod config -q
prod build
prod up -d --wait db
prod run --rm backend python manage.py check
prod run --rm backend python manage.py migrate
prod run --rm backend python manage.py collectstatic --noinput
prod up -d backend web
```

## Enable HTTPS

Create the shared proxy once. The initial HTTP configuration exposes the certificate challenge. Use your own contact email. The first switch to HTTPS recreates the proxy before the site opens to visitors.

```sh
cd ~/edge
python3 configure.py --bootstrap alpha ../sites/alpha
docker compose run --rm --no-deps nginx nginx -t
docker compose up -d nginx
docker compose run --rm certbot certonly --webroot -w /var/www/acme \
  --email operator@example.com --agree-tos --non-interactive \
  -d alpha.example.com -d www.alpha.example.com
sed -i 's|/deploy/bootstrap.conf:|/deploy/site.conf:|' compose.yaml
docker compose run --rm --no-deps nginx nginx -t
docker compose up -d nginx
docker compose exec -T nginx nginx -t
docker compose run --rm certbot renew --dry-run --no-random-sleep-on-renew
```

Schedule one renewal job per host with crontab -e. Replace the path with the absolute home directory of the operator.

```cron
17 3,15 * * * /home/operator/edge/renew.sh >> /home/operator/edge/renew.log 2>&1
```

Before adding more sites, create an executable check.sh in ~/edge that verifies the first site and exits nonzero on failure. For example, replace the sample domain below and run this once on the host.

```sh
cd ~/edge
cat > check.sh <<'SH'
#!/bin/sh
set -eu
curl -fsS --max-time 12 -o /dev/null https://alpha.example.com/
curl -fsS --max-time 12 https://alpha.example.com/api/health/ | grep -F '"ok"'
SH
chmod 700 check.sh
./check.sh
```

Verify from a separate machine. Expect HTTP to redirect to HTTPS, www to redirect to the primary domain, and the health endpoint to return an OK status. Open the homepage and admin login. Check the static CSS and review logs. Create an admin only if needed with `prod exec backend python manage.py createsuperuser` from the site directory. Back up the database, credentials and certificate volumes securely off-host and test recovery separately. Keep the generated Compose file, proxy configuration and site directories stable. Use [Add a website](SITES.md) for later sites.

```sh
curl -fsSI http://alpha.example.com/
curl -fsSI https://www.alpha.example.com/
curl -fsS https://alpha.example.com/api/health/
curl -fsS -o /dev/null https://alpha.example.com/admin/login/
curl -fsS -o /dev/null https://alpha.example.com/static/admin/css/base.css
```
