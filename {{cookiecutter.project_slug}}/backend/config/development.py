from .settings import *  # noqa: F403

DEBUG = True
ALLOWED_HOSTS = ["localhost", "127.0.0.1", "backend", "[::1]"]
UNFOLD = {**UNFOLD, "SITE_URL": "http://localhost:{{ cookiecutter.frontend_port }}/"}
