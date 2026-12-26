import subprocess
import sys

subprocess.run([sys.executable, "scripts/init-env.py"], check=True)
print("Local credentials generated. Start the project with docker compose up -d --build.")
