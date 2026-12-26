"""Add a site to a running edge without replacing its Compose project."""
import fcntl
import json
from pathlib import Path
import re
import subprocess
import tempfile


def add_site(root, project, bootstrap):
    deploy = project / "deploy"
    match = re.fullmatch(r"name: ([a-z][a-z0-9_-]{0,49})-prod",
                         (deploy / "compose.yaml").read_text().splitlines()[0])
    if not match:
        raise SystemExit("Expected a generated production project")
    slug = match[1]
    if bootstrap and bootstrap != slug:
        raise SystemExit("Bootstrap must name the site being added")
    config = (deploy / ("bootstrap.conf" if bootstrap else "site.conf")).read_text()
    names = set(re.findall(r"server_name\s+([^;]+);", config)[0].split())
    if "example.invalid" in names:
        raise SystemExit("Set the production domain first")

    def run(*args, capture=False):
        return subprocess.run(args, cwd=root, check=True, text=True,
                              stdout=subprocess.PIPE if capture else None).stdout

    def compose(*args, capture=False):
        return run("docker", "compose", *args, capture=capture)

    def nginx(*args, capture=False):
        return compose("exec", "-T", "nginx", *args, capture=capture)

    with (root / ".sites.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        current = nginx("nginx", "-T", capture=True)
        active = set()
        for line in re.findall(r"server_name\s+([^;]+);", current):
            active.update(line.split())
        sites = root / "sites"
        target = sites / (slug + ".conf")
        old = target.read_text() if target.exists() else None
        if old:
            previous = set(re.findall(r"server_name\s+([^;]+);", old)[0].split())
            if names != previous or (bootstrap and "listen 443" in old):
                raise SystemExit("Refusing to replace an existing site's domains or TLS")
        elif active & names or f"upstream {slug}_frontend " in current:
            raise SystemExit("Domain or project already served by this proxy")
        if not bootstrap and f"server {slug}-backend:8000 resolve;" not in config:
            raise SystemExit("Generate the site with the shared proxy template")

        container = compose("ps", "-q", "nginx", capture=True).strip()
        if not container:
            raise SystemExit("Start the existing proxy first")
        mounts = json.loads(run("docker", "inspect", "-f", "{{json .Mounts}}",
                                container, capture=True))
        mounted = any(m["Destination"] == "/srv/edge-sites" for m in mounts)
        sites.mkdir(exist_ok=True)
        include = root / "sites.conf"
        include.write_text("include /srv/edge-sites/*.conf;\n")
        override = root / "compose.override.yaml"
        if not mounted:
            if override.exists() and "sites.conf" not in override.read_text():
                raise SystemExit("Existing Compose override needs manual integration")
            override.write_text("""services:
  nginx:
    volumes:
      - ./sites:/srv/edge-sites:ro
      - ./sites.conf:/etc/nginx/conf.d/sites.conf:ro
""")
            nginx("mkdir", "-p", "/srv/edge-sites")
        elif "include /srv/edge-sites/*.conf;" not in current:
            raise SystemExit("Expected the shared sites include in Nginx")

        def publish(path):
            if not mounted:
                run("docker", "cp", str(path), f"{container}:/srv/edge-sites/{path.name}")

        if not bootstrap:
            backend = run("docker", "compose", "-p", slug + "-prod", "--env-file", str(deploy / ".env.production"),
                          "-f", str(deploy / "compose.yaml"), "ps", "-q", "backend",
                          capture=True).strip()
            if not backend:
                raise SystemExit("Start the site's backend and collect static files first")
            folder = sites / slug
            folder.mkdir(exist_ok=True)
            if folder.is_symlink() or (folder / "static").is_symlink():
                raise SystemExit("Refusing a symlinked static directory")
            with tempfile.TemporaryDirectory(dir=sites) as temp:
                assets = Path(temp) / "static"
                run("docker", "cp", f"{backend}:/app/staticfiles", str(assets))
                if not (assets / "admin/css/base.css").is_file():
                    raise SystemExit("Run collectstatic first")
                # Copy to an unused path. Copying into an existing directory nests
                # the source directory and leaves old assets behind.
                if not mounted:
                    remote = f"/srv/edge-sites/{slug}"
                    nginx("mkdir", "-p", remote)
                    run("docker", "cp", str(assets), f"{container}:{remote}/.next-static")
                    nginx("sh", "-ec", """
                        cd "$1"
                        test ! -e .old-static
                        if [ -d static ]; then mv static .old-static; fi
                        if ! mv .next-static static; then
                            if [ -d .old-static ]; then mv .old-static static; fi
                            exit 1
                        fi
                        rm -rf .old-static
                    """, "sh", remote)
                previous_static = Path(temp) / "previous"
                static = folder / "static"
                if static.exists():
                    static.rename(previous_static)
                try:
                    assets.rename(static)
                except Exception:
                    if previous_static.exists():
                        previous_static.rename(static)
                    raise
        try:
            target.write_text(config)
            publish(target)
            if not mounted:
                run("docker", "cp", str(include), f"{container}:/etc/nginx/conf.d/sites.conf")
            nginx("nginx", "-t")
            nginx("nginx", "-s", "reload")
        except Exception:
            if old is None:
                target.unlink(missing_ok=True)
                if not mounted:
                    nginx("rm", "-f", "/srv/edge-sites/" + target.name)
            else:
                target.write_text(old)
                publish(target)
            raise
        print("Reloaded shared Nginx for", slug)
