"""Append missing local secrets without rotating existing credentials."""
import os
import secrets
import sys
from pathlib import Path

os.umask(0o077)
path = Path(__file__).resolve().parents[1]
if sys.argv[1:] == ["--production"]:
    path = path / "deploy/.env.production"
elif not sys.argv[1:]:
    path = path / ".env"
else:
    sys.exit("Use --production or no arguments.")
path.touch(mode=0o600, exist_ok=True)
path.chmod(0o600)
content = path.read_text()
keys = {line.partition("=")[0] for line in content.splitlines()}
with path.open("a") as stream:
    if content and not content.endswith("\n"):
        stream.write("\n")
    for key in ("DJANGO_SECRET_KEY", "POSTGRES_PASSWORD", "APP_DB_PASSWORD"):
        if key not in keys:
            stream.write(f"{key}={secrets.token_hex(48)}\n")
