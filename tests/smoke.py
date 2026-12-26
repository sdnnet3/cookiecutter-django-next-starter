"""Exercise the generator and a disposable stack. Requires Python 3 and Docker."""
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile
import time
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]


def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return str(sock.getsockname()[1])


def fetch(port_number, path):
    for attempt in range(40):
        try:
            with urlopen(f"http://127.0.0.1:{port_number}{path}", timeout=30) as r:
                return r.read().decode()
        except OSError:
            if attempt == 39:
                raise
            time.sleep(2)


def test(root):
    def generate(*args, valid=True):
        result = subprocess.run(
            [ROOT / "create.sh", "--no-input", *args], cwd=root,
            stdin=subprocess.DEVNULL, check=valid, capture_output=not valid,
        )
        if not valid:
            assert result.returncode != 0, "Invalid input was accepted"
            assert b"Use two different ports" in result.stdout + result.stderr
            print("Duplicate ports correctly rejected.", flush=True)

    generate("project_slug=bad_ports", "frontend_port=8001", valid=False)
    generate()
    default = root / "example_project"
    slug = "test_" + secrets.token_hex(6)
    front, back = port(), port()
    while front == back:
        back = port()
    generate("project_name=Studio Demo", f"project_slug={slug}",
             f"frontend_port={front}", f"backend_port={back}", "production_domain=studio.example.com")
    project = root / slug
    keys = set()
    for folder in (default, project):
        env = folder / ".env"
        assert env.stat().st_mode & 0o077 == 0
        values = dict(line.split("=", 1) for line in env.read_text().splitlines())
        for name in ("APP_DB_PASSWORD", "POSTGRES_PASSWORD", "DJANGO_SECRET_KEY"):
            value = values[name]
            assert len(value) >= 32 and value not in keys
            keys.add(value)
        assert (folder / "AGENTS.md").exists()
        assert not (folder / ".git").exists()
        workflow = (folder / ".github/workflows/checks.yml").read_text()
        assert "${{ github.run_id }}" in workflow and "{% raw" not in workflow
        assert json.loads((folder / "frontend/package.json").read_text())["name"] == folder.name
        subprocess.run(["docker", "compose", "config", "--quiet"], cwd=folder, check=True)

    subprocess.run(["python3", "scripts/init-env.py", "--production"], cwd=project, check=True)
    production = ["docker", "compose", "--env-file", "deploy/.env.production",
                  "-f", "deploy/compose.yaml", "-p", slug + "-prod"]
    assert "studio.example.com" in (project / "deploy/site.conf").read_text()
    assert "server.conf" not in (project / "deploy/compose.yaml").read_text()
    assert not list(project.rglob("server.conf"))
    proxy = root / "edge"
    proxy.mkdir()
    for filename in ("configure.py", "common.conf"):
        (proxy / filename).write_text((ROOT / "edge" / filename).read_text())
    subprocess.run(["python3", proxy / "configure.py", project], check=True)
    expected = {"driver": "json-file", "options": {"max-size": "10m", "max-file": "3"}}
    for command, cwd, services in [
        (production, project, {"backend", "web", "db"}),
        (["docker", "compose", "--profile", "certs"], proxy, {"nginx", "certbot"}),
    ]:
        config = json.loads(subprocess.check_output([*command, "config", "--format", "json"], cwd=cwd))
        assert set(config["services"]) == services
        for service in services:
            assert config["services"][service]["logging"] == expected
    subprocess.run([*production, "build", "backend", "web"], cwd=project, check=True)

    # Bind-mounted npm files must belong to the runner to allow cleanup.
    (project / "compose.override.yaml").write_text(
        f'services:\n  frontend:\n    user: "{os.getuid()}:{os.getgid()}"\n'
        '    environment:\n      HOME: /tmp\n'
    )
    env = {k: v for k, v in os.environ.items()
           if not k.startswith("COMPOSE_") and k not in values}
    env["COMPOSE_PROJECT_NAME"] = slug

    def run(*args):
        subprocess.run(args, cwd=project, env=env, check=True, stdin=subprocess.DEVNULL)

    def compose(*args):
        run("docker", "compose", *args)

    try:
        compose("up", "--build", "-d", "--wait", "--wait-timeout", "180")
        for args in (["makemigrations", "--check", "--dry-run"], ["test", "--noinput"]):
            compose("exec", "-T", "backend", "python", "manage.py", *args)
        assert json.loads(fetch(back, "/api/health/")) == {"status": "ok"}
        assert "Studio Demo" in fetch(back, "/admin/")
        page = fetch(front, "/")
        assert "PostgreSQL connected" in page and f"localhost:{back}/admin/" in page
        compose("exec", "-T", "frontend", "sh", "-ec",
                "npm run lint && npm run typecheck && npm run build")
        run("./scripts/backup.sh")
        dump, = (project / "backups").glob("*.dump")
        run("./scripts/check-restore.sh", str(dump))
    finally:
        compose("down", "--volumes", "--rmi", "local")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="starter-smoke-") as tmp:
        test(Path(tmp))
    print("Template checks passed.")
