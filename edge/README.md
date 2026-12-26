# Shared Nginx

Use one proxy per host. Each generated site has unique Docker aliases for Gunicorn and Next.js. Only those services join django-edge. PostgreSQL stays on the private site network. Nginx serves the collected static files. Keep all project names, hostnames and www aliases unique.

- [Start a new server and first website](SERVER.md)
- [Add a website to an existing server](SITES.md)

Use ~/edge for the shared proxy and preserve existing certificate and ACME volumes. Install the setup scripts there. Each operator keeps [server settings](SITES.md#private-operator-configuration) outside Git. On an older proxy the add command copies new files into the active container and writes a Compose override for future recreation. Keep sites/, sites.conf and compose.override.yaml alongside compose.yaml. Run Docker Compose from that directory to include the override. Adding a site validates the proxy and reloads Nginx in place.

## Production defaults

The generated proxy and site stacks use Docker's json-file driver with max-size 10m and max-file 3. Nginx sends exactly one Strict-Transport-Security header with max-age=3600 on HTTPS responses, including redirects and errors. Django trusts the proxy's HTTPS signal when TRUST_NGINX is enabled. Plain HTTP remains available for certificate challenges and redirects.

These defaults apply to newly generated configurations. Adding a site to an existing proxy preserves its Compose settings. Run `bash tests/shared.sh` for the two-site HTTPS checks and `python3 tests/smoke.py` to validate logging for all five production services.
