#!/usr/bin/env bash
# Tests the two images by checking their contents and installing a new Drupal 11 site.
# Usage: test.sh <runtime image> <dev image>
set -euo pipefail
runtime="${1:?Usage: test.sh <runtime image> <dev image>}"
dev="${2:?Usage: test.sh <runtime image> <dev image>}"
id="drupal-image-test-$$"
work="$(mktemp -d)"
cleanup() {
  docker rm -f "$id-web" "$id-db" >/dev/null 2>&1 || true
  docker network rm "$id" >/dev/null 2>&1 || true
  chmod -R u+w "$work" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT
ok() { echo "ok    $1"; }
fail() { echo "FAIL  $1" >&2; docker logs --tail 20 "$id-web" 2>&1 || true; exit 1; }

for image in "$runtime" "$dev"; do
  docker run --rm "$image" php -r 'exit(PHP_MAJOR_VERSION === 8 && PHP_MINOR_VERSION === 5 ? 0 : 1);' || fail "$image: PHP is not 8.5"
  docker run --rm "$image" sh -c '. /etc/os-release && [ "$VERSION_ID" = 13 ]' || fail "$image: Debian is not 13"
  docker run --rm "$image" php -r '
    foreach (["apcu","gd","intl","mbstring","pdo_mysql","zip","Zend OPcache"] as $e) if (!extension_loaded($e)) { echo "missing $e\n"; exit(1); }
    foreach (["FreeType","JPEG","PNG","WebP","AVIF"] as $f) if (empty(gd_info()["$f Support"])) { echo "gd: no $f\n"; exit(1); }
  ' || fail "$image: PHP extensions"
done
ok "PHP 8.5, Debian 13 and extensions"

docker run --rm "$runtime" sh -c 'apache2ctl -M 2>/dev/null' > "$work/modules"
for m in expires headers rewrite; do grep -q "${m}_module" "$work/modules" || fail "Apache module $m"; done
ok "Apache modules"

docker run --rm "$dev" sh -c 'composer --version && git --version && patch --version && unzip -v && mariadb --version' >/dev/null 2>&1 || fail "dev tools"
if docker run --rm "$runtime" sh -c 'command -v composer || command -v git || command -v mariadb' >/dev/null; then fail "runtime image contains the dev tools"; fi
ok "Tools only in the dev image"

# A new site, with both images running as the current user, as in local development.
user="$(id -u):$(id -g)"
mkdir "$work/site"
docker run --rm --user "$user" -e HOME=/tmp -v "$work/site:/var/www/html" "$dev" sh -c '
  composer create-project "drupal/recommended-project:^11" . --no-interaction --no-progress --quiet &&
  composer require "drush/drush:^13" --no-interaction --no-progress --quiet' || fail "composer create-project"
ok "Composer builds a new Drupal 11 project"

docker network create "$id" >/dev/null
docker run -d --name "$id-db" --network "$id" -e MARIADB_ROOT_PASSWORD=test -e MARIADB_DATABASE=drupal \
  mariadb:11.8 --transaction-isolation=READ-COMMITTED >/dev/null
for _ in $(seq 60); do
  docker exec "$id-db" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1 && break
  sleep 1
done
docker run -d --name "$id-web" --network "$id" --user "$user" -p 127.0.0.1::80 -v "$work/site:/var/www/html" "$runtime" >/dev/null
docker exec "$id-web" drush site:install standard --yes --quiet --site-name="Image test" \
  --db-url="mysql://root:test@$id-db/drupal" || fail "drush site:install"
# A new site sends visitors to an admin page until a front page is chosen.
docker exec "$id-web" drush config:set system.site page.front /user/login --yes --quiet
url="http://$(docker port "$id-web" 80/tcp | head -1)"
curl -fsS -m 60 -o "$work/front.html" "$url/" && grep -q "Image test" "$work/front.html" || fail "front page"
curl -fsS -m 60 -o "$work/login.html" "$url/user/login" && grep -q 'name="pass"' "$work/login.html" || fail "clean URLs"
ok "Drupal installs and shows its pages"
if docker logs "$id-web" 2>&1 | grep -iE "php (warning|error|fatal|notice|deprecated)"; then fail "PHP messages in the log"; fi
ok "No PHP warnings"

docker exec "$id-web" drush php:eval '
  foreach (["jpeg", "png", "webp", "avif"] as $type) {
    $im = imagecreatetruecolor(400, 200);
    $file = "/tmp/test.$type";
    ("image" . $type)($im, $file);
    $image = \Drupal::service("image.factory")->get($file);
    if (!$image->isValid() || !$image->scale(100) || !$image->save("/tmp/small.$type") || getimagesize("/tmp/small.$type")[0] !== 100) {
      throw new \Exception("Cannot resize $type");
    }
  }' || fail "resizing pictures"
ok "Resizes JPEG, PNG, WebP and AVIF"

if [ -n "$(find "$work/site" ! -user "$(id -u)" -print -quit)" ]; then fail "some files belong to another user"; fi
ok "Files belong to the user running the containers"

# The usual way on a server: Apache starts as root and serves pages as www-data.
docker rm -f "$id-web" >/dev/null
docker run -d --name "$id-web" --network "$id" -p 127.0.0.1::80 -v "$work/site:/var/www/html:ro" "$runtime" >/dev/null
url="http://$(docker port "$id-web" 80/tcp | head -1)"
sleep 2
curl -fsS -m 60 "$url/core/misc/drupal.js" >/dev/null || fail "running as www-data"
# At least one Apache process belongs to user 33, www-data.
docker exec -u www-data "$id-web" sh -c 'grep -qsE "^Uid:[[:space:]]+33[[:space:]]" $(grep -lsx "Name:[[:space:]]*apache2" /proc/[0-9]*/status)' || fail "Apache is not using www-data"
ok "Runs as www-data"
echo "All tests passed"
