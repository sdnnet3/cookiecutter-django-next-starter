# Starter maintenance

- For Django design and review, consult relevant [Django Antipatterns](https://www.django-antipatterns.com/) examples. Check advice against the installed Django version, project conventions and official Django documentation.
- Edit the source under {{cookiecutter.project_slug}} for changes that belong in generated projects. Root workflows and tests belong to the generator.
- Keep the default stack PostgreSQL-only. Keep generated names, ports and credentials isolated. Never copy local .env files, database dumps, Git history or customer data.
- Preserve Cookiecutter raw blocks around GitHub Actions expressions.
- Run python3 tests/smoke.py from this repository after changes. It creates temporary projects and removes only its disposable Compose stack.
- Check the generated README and AGENTS.md when changing developer commands. Keep production releases separate from testing. Deploy only with explicit approval.

## Hosting and checks

- Prefer modular designs when components have separate responsibilities or release schedules. Keep related code together when splitting it adds unnecessary coordination.

- Use edge/SERVER.md for a fresh host and edge/SITES.md for additions. Preserve existing applications, certificate volumes and ACME data. Keep operator configuration outside Git and generated projects. Use only synthetic settings for tests.
- Keep the local launcher in new-site.sh, SSH provisioning in edge/provision.sh and test fixtures in tests/. The launcher targets the configured host only with --deploy and a typed domain. Never use it for a test against the live server.
- Run bash tests/launch.sh for launcher changes, bash tests/launch.sh --releases for update or rollback changes and bash tests/shared.sh for proxy changes. Both use isolated Docker projects and local certificates. Keep their test names, networks and cleanup scoped to the generated project. Check the generated deployment guide when changing production commands.
