import argparse
import json
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parent
mounts = [
    "./common.conf:/etc/nginx/conf.d/default.conf:ro",
    "certs:/etc/letsencrypt:ro",
    "acme:/var/www/acme:ro",
    "./sites:/srv/edge-sites:ro",
    "./sites.conf:/etc/nginx/conf.d/sites.conf:ro",
]
volumes = {"certs": {}, "acme": {}}
domains = set()
slugs = set()
parser = argparse.ArgumentParser()
parser.add_argument("--bootstrap")
parser.add_argument("--add", action="store_true")
parser.add_argument("--edge-root", type=Path, help="Existing proxy directory for --add")
parser.add_argument("sites", nargs="+")
args = parser.parse_args()
if args.add:
    from add_site import add_site
    if len(args.sites) != 1:
        parser.error("--add requires one checkout")
    add_site((args.edge_root or root).resolve(), Path(args.sites[0]).resolve(), args.bootstrap)
    sys.exit()
if args.edge_root:
    parser.error("--edge-root requires --add")
if (root / "compose.yaml").exists():
    sys.exit("Existing proxy configuration. Use --add to avoid replacing it.")
(root / "sites").mkdir(exist_ok=True)
(root / "sites.conf").write_text("include /srv/edge-sites/*.conf;\n")
for directory in args.sites:
    deploy = Path(directory).resolve() / "deploy"
    slug = (deploy / "compose.yaml").read_text().splitlines()[0].removeprefix("name: ").removesuffix("-prod")
    if not re.fullmatch("[a-z][a-z0-9_-]{0,49}", slug) or slug in slugs:
        sys.exit("Invalid or duplicate project name")
    slugs.add(slug)
    config = deploy / "site.conf"
    domain = re.search(r"server_name ([^ ;]+)", config.read_text())[1]
    names = {domain, "www." + domain}
    if domains & names:
        sys.exit(f"Duplicate hostname: {domain}")
    domains.update(names)
    if slug == args.bootstrap:
        config = deploy / "bootstrap.conf"
    mounts.append(f"{config}:/etc/nginx/conf.d/{slug}.conf:ro")
    (root / "sites" / slug / "static").mkdir(parents=True, exist_ok=True)
    name = f"{slug}-prod_static"
    volumes[name] = {"external": True}
    mounts.append(f"{name}:/srv/edge-sites/{slug}/static:ro")
if args.bootstrap and args.bootstrap not in slugs:
    sys.exit("Unknown bootstrap site")
logging = {"driver": "json-file", "options": {"max-size": "10m", "max-file": "3"}}
compose = {
    "name": "django-edge",
    "services": {
        "nginx": {
            "image": "nginx:stable-alpine",
            "logging": logging,
            "restart": "unless-stopped",
            "networks": {"default": {"aliases": sorted(domains)}},
            "ports": ["${HTTP_BIND:-80}:80", "${HTTPS_BIND:-443}:443"],
            "volumes": mounts,
        },
        "certbot": {
            "image": "certbot/certbot:latest",
            "logging": logging,
            "profiles": ["certs"],
            "volumes": ["certs:/etc/letsencrypt", "acme:/var/www/acme"],
        },
    },
    "networks": {"default": {"external": True, "name": "${EDGE_NETWORK:-django-edge}"}},
    "volumes": volumes,
}
(root / "compose.yaml").write_text(json.dumps(compose, indent=2) + "\n")
