#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME="ail-test-$(date +%s)-$$"
export AIL_PORT=${AIL_PORT:-17000}

cleanup() {
    docker compose down --volumes
}
trap cleanup EXIT

docker compose config --quiet
docker compose up --build --wait --wait-timeout 420
docker compose exec -T web python -c "from nltk.tokenize import word_tokenize; assert word_tokenize('AIL works.') == ['AIL', 'works', '.']"
docker compose exec -T web python - submit < tests/smoke.py
before=$(docker compose exec -T web sha256sum /var/lib/ail/DEFAULT_PASSWORD /var/lib/ail/server.crt)
docker compose down
docker compose up --wait --wait-timeout 420
docker compose exec -T web python - verify < tests/smoke.py
after=$(docker compose exec -T web sha256sum /var/lib/ail/DEFAULT_PASSWORD /var/lib/ail/server.crt)
test "$before" = "$after"
