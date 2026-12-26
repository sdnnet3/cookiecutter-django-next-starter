# Sourced by launch.sh in its isolated SSH and HTTPS fixture.
project="$HOME/sites/$slug"
site="$work/$slug"
cp "$project/deploy/compose.yaml" "$site/deploy/compose.yaml"
git -C "$site" init -q -b main
git -C "$site" config user.name 'Local test'
git -C "$site" config user.email 'test@example.invalid'
commit() {
  git -C "$site" add -A
  git -C "$site" commit -qm "$1"
}
commit 'Initial project'
printf 'cancel\n' | "$root/release-site.sh" "$slug"
test ! -e "$project/releases"
if "$root/release-site.sh" --rollback primary; then
  echo 'Reserved slug was accepted' >&2
  exit 1
fi
echo 'Testing update'
sed -i 's/>Beta</>Updated beta</' "$site/frontend/app/page.tsx"
mkdir -p "$site/backend/config/static"
echo "updated" > "$site/backend/config/static/version.txt"
commit 'Update homepage and static files'
printf 'update %s\n' "$slug" | "$root/release-site.sh" "$slug"
updated=$(cat "$project/deployed-release")
test "$(cat "$project/previous-release")" = base
curl -fsS "https://$domain/" | grep -q 'Updated beta'
curl -fsS "https://$domain/static/version.txt" | grep -Fx updated
test -s "$project/releases/$updated/backend.id"
test -s "$project/releases/$updated/web.id"
test -n "$(find "$project/releases/$updated/backups" -name '*.dump' -size +0c -print -quit)"
echo 'Testing rollback'
printf 'rollback %s\n' "$slug" | "$root/release-site.sh" --rollback "$slug"
test "$(cat "$project/deployed-release")" = base
test "$(cat "$project/previous-release")" = "$updated"
curl -fsS "https://$domain/" | grep -q '>Beta<'
test "$(curl -sS -o /dev/null -w '%{http_code}' "https://$domain/static/version.txt")" = 404
echo 'Testing failed release'
sed -i 's/"status": "ok"/"status": "broken"/' "$site/backend/config/api.py"
commit 'Simulate a failed health check'
if printf 'update %s\n' "$slug" | "$root/release-site.sh" "$slug" > "$work/failed-release.log" 2>&1; then
  echo 'Broken release succeeded' >&2
  exit 1
fi
grep -Fq 'Restored base.' "$work/failed-release.log"
test "$(cat "$project/deployed-release")" = base
test "$(cat "$project/previous-release")" = "$updated"
curl -fsS "https://$domain/" | grep -q '>Beta<'
test "$(curl -sS -o /dev/null -w '%{http_code}' "https://$domain/static/version.txt")" = 404
curl -fsS "https://$domain/api/health/" | grep -Fq '"ok"'
test "$before" = "$(proxy ps -q nginx)"
"$edge/check.sh"
test "$(docker inspect -f '{{.Image}}' "$slug-prod-backend-1")" = "$(cat "$project/releases/base/backend.id")"
test "$(docker inspect -f '{{.Image}}' "$slug-prod-web-1")" = "$(cat "$project/releases/base/web.id")"
echo 'Release tests passed'
