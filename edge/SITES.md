# Add a website to a running shared proxy

Use a unique slug, primary domain and www alias. Each site has its own credentials, database, Compose name and volumes. Only the shared proxy publishes ports. Confirm the target, DNS, available disk space and approval before publishing. Keep the working proxy and its existing certificates.

## Private operator configuration

Each operator has a separate file in their Linux home directory. The launcher reads literal key-value pairs and never sources this file as shell code. It requires a regular file owned by the current user with mode 600. There is no default server. Local generation requires no configuration. The file and SSH key stay on the operator's machine and are excluded from generated projects and release archives.

From the cookie cutter checkout, create the file once. The sample uses a documentation-only IP address.

```sh
config="$HOME/.config/cookiecutter-django-next-starter"
mkdir -p -m 700 "$config"
install -m 600 edge/server.conf.example "$config/server.conf"
```

Edit server.conf privately. Set SERVER_HOST to the host IPv4 address or hostname with one IPv4 address, SSH_USER to the remote login, and SSH_KEY to the local private key path (absolute or starting with ~/). Use PROTECTED_SLUG and PROTECTED_DOMAIN for the existing site that the launchers must refuse to replace. Do not store key contents in this file. Do not overwrite an existing configuration with the sample. Each operator needs their own access and SSH key.

## Publish a new starte

The launcher expects a running proxy at ~/edge with configure.py, add_site.py and an executable check.sh for verifying the incumbent site. See [the first server setup](SERVER.md) for these prerequisites. Both names must resolve to the configured host. Check any AAAA records too.

Choose one command from ~/projects. Replace the sample values. The first is local only. The second creates a fresh project and publishes it after you type the domain. The two commands require different unused folders if you run both.

```sh
cd ~/projects
./cookiecutter-django-next-starter/new-site.sh studio studio.example.com 'Studio Tools' 3001 8001
./cookiecutter-django-next-starter/new-site.sh --deploy beta beta.example.com 'Beta Studio' 3002 8002
```

The launcher uploads application source to ~/sites/beta, generates deploy/.env.production there, runs checks and migrations, and collects static files. It adds the challenge route, obtains a certificate, installs HTTPS and verifies both sites. The existing site stays in place. Recheck with `~/edge/check.sh` on the host. The launcher has passed an isolated test with simulated SSH, DNS and certificate issuance.

## Other hosts or an existing checkout

Follow the [base server guide](SERVER.md) to prepare a new host. For an existing host, transfer the new project's source only, build its private stack and run its deploy/README.md steps. Use the actual proxy directory, such as ~/edge. Use the actual checkout path. Do not replace the proxy's Compose file or re-run first-server setup.

```sh
cd ~/edge
site="$HOME/sites/beta"
python3 configure.py --add --bootstrap beta "$site"
docker compose run --rm certbot certonly --webroot -w /var/www/acme \
  --cert-name beta.example.com -d beta.example.com -d www.beta.example.com
python3 configure.py --add "$site"
docker compose exec -T nginx nginx -t
```

Verify the original and new domains after both reloads. On the current host use ./check.sh. For the new site check HTTPS, www redirect, /api/health/, /admin/login/ and /static/admin/css/base.css. Confirm its homepage shows the correct project. Keep the shared cron job. Use the final --add command after a later static-file or routing change. Keep the active Compose override, sites directory and sites.conf. Use Docker Compose from the proxy directory so it picks up the override. Avoid recreating the proxy for routine additions.

## Interrupted deployment

Inspect only the new site's directory, its Docker project and the site's proxy configuration. A failed certificate request can leave an HTTP challenge route. Correct DNS or the certificate issue, then resume from the certificate command and final --add. If HTTPS is already installed, repeat the checks. Do not rerun the launcher over an existing project. Avoid deleting shared volumes, removing other sites or using a global Docker prune.

## Update or roll back an existing site

Use the WSL checkout of the shared cookie cutter from ~/projects. The following examples target a site already provisioned at ~/sites/beta on the configured host. Use a clean Git checkout at ~/projects/beta with the matching generated deploy files. The first update records the running images as the baseline. The launcher takes committed source from local HEAD, so review and test that commit before approving it.

```sh
cd ~/projects
./cookiecutter-django-next-starter/release-site.sh beta
```

Review the commit and type `update beta` to proceed. The script checks existing routes, builds two tagged images, verifies a PostgreSQL backup with pg_restore, runs migrations and collects static files. It switches only the target site's application containers. The proxy helper replaces the site's static files, validates the configuration and reloads Nginx. The script verifies the running image IDs, the protected site and all managed HTTPS sites before recording the release. The proxy helper is sent with the release and runs from a temporary directory. The host's installed tools remain in place.

To reverse the last successful switch, review the displayed target and type `rollback beta` when prompted.

```sh
cd ~/projects
./cookiecutter-django-next-starter/release-site.sh --rollback beta
```

Rollback uses the prior images and recollects their static files. A failed activation triggers an attempt to restore the prior pair. If recovery fails, stop and inspect the site before retrying. Rollback never reverses migrations or restores data. Keep migrations backward compatible and test a database restore separately. Backups are stored under the release's backups directory. Keep the release folders and tagged images. The launcher rejects changes to the production Compose file or the site's Nginx configuration. Handle those separately.

For a local end-to-end test with simulated SSH, DNS and certificate issuance, run `bash tests/launch.sh --releases` from the cookie cutter checkout. It exercises update, manual rollback and automatic recovery after a broken health check. Never point that test at production.
