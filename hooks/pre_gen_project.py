import re
import sys

name = {{ cookiecutter.project_name | tojson }}
slug = {{ cookiecutter.project_slug | tojson }}
ports = [{{ cookiecutter.frontend_port | tojson }}, {{ cookiecutter.backend_port | tojson }}]
if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 ._-]{0,59}", name):
    sys.exit("Use a short project name with letters, numbers, spaces, dots, underscores or hyphens.")
if not re.fullmatch(r"[a-z][a-z0-9_-]{0,49}", slug):
    sys.exit("Use a lowercase slug starting with a letter. Hyphens and underscores are allowed.")
if len(set(ports)) != 2 or not all(re.fullmatch(r"[1-9][0-9]{3,4}", p) and 1024 <= int(p) <= 65535 for p in ports):
    sys.exit("Use two different ports between 1024 and 65535.")

domain = {{ cookiecutter.production_domain | tojson }}
if len(domain) > 249 or not re.fullmatch(r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}", domain):
    sys.exit("Use a lowercase production hostname without a scheme or port.")
