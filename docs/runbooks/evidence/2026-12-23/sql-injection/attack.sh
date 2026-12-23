#!/usr/bin/env bash
# Sends classic SQL injection attempts to the demo's own status page. GET only, so nothing can be stored.
# 403: the firewall blocked it. 400: it reached the application, which refused it because it is not an id.
# Usage: attack.sh <output file>
site=https://loan-portal.lab.shravanbotuku.dev
attacks=("' OR '1'='1" "' OR 1=1 --" "1; DROP TABLE applications; --" "' UNION SELECT username, password FROM users --"
  "1' AND SLEEP(5) --" "'; SELECT pg_sleep(5); --" "admin'--" "1' AND 1=CAST((SELECT version()) AS int) --"
  "' UNION SELECT table_name, NULL FROM information_schema.tables --" "1' ORDER BY 10 --")
{
  echo "# $(date -u +%FT%TZ)  status  seconds  attack"
  for a in "${attacks[@]}"; do
    printf '%s  %s\n' "$(curl -sS -o /dev/null --max-time 10 -A sql-injection-test/1.0 -G "$site/status" --data-urlencode "id=$a" -w '%{http_code}  %{time_total}')" "$a"
  done
  echo "# normal requests: home $(curl -s -o /dev/null --max-time 10 -A sql-injection-test/1.0 -w '%{http_code}' $site/)" \
    "unknown id $(curl -s -o /dev/null --max-time 10 -A sql-injection-test/1.0 -w '%{http_code}' "$site/status?id=00000000-0000-4000-8000-000000000000")"
} | tee "$1"
