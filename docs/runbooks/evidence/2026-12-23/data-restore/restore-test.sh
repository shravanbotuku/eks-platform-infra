#!/usr/bin/env bash
# Deletes the loan data on purpose and brings it back from the AWS backup, with times.
#   prepare  adds 40 made-up applications through the public site, counts everything, keeps a safety copy
#   delete   sends one last application, then deletes all applications and decisions (asks first)
#   recover  restores to just before the delete into a second, temporary database, and copies the data back
#   cleanup  removes the temporary database and the tools pod (asks first)
set -euo pipefail
cd "$(dirname "$0")"
export AWS_PROFILE=lab-admin AWS_REGION=us-east-1 AWS_PAGER="" MSYS_NO_PATHCONV=1
source_db=platform-dev-loan-review
copy_db=platform-dev-loan-review-restore-test
site=https://loan-portal.lab.shravanbotuku.dev
pod=restore-test-tools
mkdir -p results private # private: the safety copy, never evidence

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
note() { echo "$(now)  $*" | tee -a results/timeline.txt; }
plain() { tr -d '\r'; }
hide() { sed -E 's/[0-9]{12}/<account>/g'; }
die() { echo "STOPPED: $*" >&2; exit 1; }
db() { aws rds describe-db-instances --db-instance-identifier "$1" --query "DBInstances[0].$2" --output text 2> >(hide >&2) | plain; }

# in_pod <host> <user> <program and arguments>: runs a PostgreSQL tool in the pod, with the rest of stdin as its input.
in_pod() {
  local host=$1 user=$2 token; shift 2
  token=$(aws rds generate-db-auth-token --hostname "$host" --port 5432 --username "$user" | plain)
  { printf '%s\n' "$token"; cat; } | kubectl exec -i -n database-setup "$pod" -- sh -c '
    IFS= read -r PGPASSWORD; export PGPASSWORD PGSSLMODE=verify-full PGSSLROOTCERT=/setup/rds-ca.pem PGCONNECT_TIMEOUT=10
    export PGHOST="$1" PGUSER="$2" PGDATABASE=loan_review; shift 2; exec "$@"' sh "$host" "$user" "$@"
}
sql() { in_pod "$1" "$2" psql -XqAt -v ON_ERROR_STOP=1 | plain; }
# Counts, and one checksum over every column of every row. The checksum shows nothing of the data itself.
fingerprint() {
  sql "$1" api <<'SQL'
SET timezone = 'UTC';
SELECT 'applications ' || count(*) || ' ' || coalesce(md5(string_agg(a::text, '|' ORDER BY id)), 'none') FROM api.applications a;
SELECT 'decisions ' || count(*) || ' ' || coalesce(md5(string_agg(d::text, '|' ORDER BY application_id)), 'none') FROM api.decisions d;
SQL
}
audit_count() { sql "$1" audit <<< "SELECT 'audit events ' || count(*) FROM audit.audit_events;"; }
apply_for_loan() { # prints the application id
  curl -sS --max-time 15 -A restore-test/1.0 "$site/apply" --data-urlencode "name=$1" --data-urlencode "email=$2@example.com" \
    --data-urlencode "amount=$3" --data-urlencode "termMonths=$4" --data-urlencode "purpose=$5" |
    grep -oE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' | head -1
}
page() { curl -sS -o /dev/null --max-time 15 -A restore-test/1.0 -w '%{http_code}' "$site/status?id=$1"; }

case "${1:-}" in
prepare)
  [ ! -f results/before.txt ] || die "already prepared; results/before.txt exists"
  host=$(db $source_db Endpoint.Address)
  kubectl apply -f tools-pod.yaml
  kubectl wait -n database-setup --for=condition=Ready pod/$pod --timeout=90s
  names=("Asha Rao" "Ben Carter" "Chloe Martin" "Daniel Kim" "Elena Rossi" "Farid Khan" "Grace Lee" "Hugo Silva")
  purposes=("Home repairs" "Used car" "College fees" "Medical bill" "New laptop")
  terms=(12 24 36 48 60)
  for i in $(seq 1 40); do
    id=$(apply_for_loan "${names[i % 8]}" "restore.test.$i" $((1000 + i * 137)) "${terms[i % 5]}" "${purposes[i % 5]}") || true
    [ -n "$id" ] || die "application $i was not accepted"
    echo "$id" > private/one-id.txt
  done
  sleep 5
  { fingerprint "$host"; audit_count "$host"; } | tee results/before.txt
  in_pod "$host" api pg_dump --data-only --inserts --on-conflict-do-nothing -t api.applications -t api.decisions < /dev/null > private/safety-copy.sql
  [ "$(grep -c '^INSERT INTO api.applications' private/safety-copy.sql)" = "$(awk '/^applications/{print $2}' results/before.txt)" ] || die "the safety copy is not complete"
  note "prepared: $(paste -sd';' results/before.txt | sed 's/;/; /g')"
  ;;
delete)
  [ -s private/safety-copy.sql ] || die "run prepare first"
  [ ! -f results/delete-point.txt ] || die "already deleted; run recover"
  host=$(db $source_db Endpoint.Address)
  read -r -p "This deletes ALL loan applications and decisions in the dev database. Type delete to go on: " answer
  [ "$answer" = delete ] || die "nothing was deleted"
  last=$(apply_for_loan "Last Applicant" "restore.test.last" 4242 24 "Sent seconds before the delete") || true
  [ -n "$last" ] || die "the last application was not accepted; nothing was deleted"
  echo "$last" > private/last-id.txt
  sleep 2
  fingerprint "$host" > results/just-before-delete.txt
  note "one more application sent; $(paste -sd';' results/just-before-delete.txt | sed 's/;/; /g'); its status page: $(page "$last")"
  # The restore point is a whole second, at least 3 s after the last application and 3 s before the delete.
  sql "$host" api > results/delete-point.txt <<'SQL'
SELECT to_char(date_trunc('second', clock_timestamp() AT TIME ZONE 'UTC') + interval '1 second', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
SELECT pg_sleep(4) IS NULL;
BEGIN;
DELETE FROM api.decisions;
DELETE FROM api.applications;
COMMIT;
SQL
  sed -i -n 1p results/delete-point.txt
  note "DELETED; last good moment $(cat results/delete-point.txt)"
  { fingerprint "$host"; audit_count "$host"; } | tee results/after-delete.txt
  note "status page of the last application now: $(page "$last")"
  ;;
recover)
  [ -s results/delete-point.txt ] || die "run delete first"
  point=$(cat results/delete-point.txt)
  host=$(db $source_db Endpoint.Address)
  note "recovery started"
  until latest=$(db $source_db LatestRestorableTime) && [ "$(date -ud "$latest" +%s)" -ge "$(date -ud "$point" +%s)" ]; do
    echo "waiting for the backup to reach $point (now $latest)"; sleep 15
  done
  note "backup reaches the last good moment (up to $latest)"
  if ! aws rds describe-db-instances --db-instance-identifier $copy_db > /dev/null 2>&1; then
    groups=$(db $source_db 'VpcSecurityGroups[].VpcSecurityGroupId')
    aws rds restore-db-instance-to-point-in-time --source-db-instance-identifier $source_db \
      --target-db-instance-identifier $copy_db --restore-time "$point" --db-instance-class db.t4g.micro \
      --db-subnet-group-name "$(db $source_db DBSubnetGroup.DBSubnetGroupName)" --vpc-security-group-ids $groups \
      --db-parameter-group-name "$(db $source_db 'DBParameterGroups[0].DBParameterGroupName')" \
      --enable-iam-database-authentication --no-publicly-accessible --no-multi-az --no-deletion-protection \
      --query DBInstance.DBInstanceStatus --output text 2> >(hide >&2)
    note "restore into a second database asked for"
  fi
  seen=""
  until [ "$seen" = available ]; do
    state=$(db $copy_db DBInstanceStatus)
    [ "$state" = "$seen" ] || note "second database: $state"
    seen=$state; [ "$seen" = available ] || sleep 10
  done
  copy_host=$(db $copy_db Endpoint.Address)
  for try in $(seq 1 30); do
    fingerprint "$copy_host" > results/restored-copy.txt 2> private/connect.txt && break
    [ "$try" -lt 30 ] || die "cannot sign in to the second database: $(tail -2 private/connect.txt)"
    sleep 10
  done
  cmp -s results/just-before-delete.txt results/restored-copy.txt || die "the restored data differs from the data before the delete; nothing was copied back"
  note "second database holds exactly the data from before the delete"
  in_pod "$copy_host" api pg_dump --data-only --inserts --on-conflict-do-nothing -t api.applications -t api.decisions < /dev/null > private/restored.sql
  in_pod "$host" api psql -Xq -v ON_ERROR_STOP=1 --single-transaction < private/restored.sql > /dev/null
  { fingerprint "$host"; audit_count "$host"; } | tee results/after-recovery.txt
  note "data copied back; status page of the last application: $(page "$(cat private/last-id.txt)")"
  if cmp -s results/just-before-delete.txt <(grep -v '^audit' results/after-recovery.txt); then note "RECOVERED: every row and column is the same as before the delete"
  else note "the live data is not the same as before the delete: compare the files in results/ (applications sent since then also show up)"; fi
  ;;
cleanup)
  read -r -p "This deletes the temporary database $copy_db and the tools pod. Type cleanup to go on: " answer
  [ "$answer" = cleanup ] || die "nothing was removed"
  grep -q RECOVERED results/timeline.txt || die "the data is not marked as recovered; keeping everything"
  aws rds delete-db-instance --db-instance-identifier $copy_db --skip-final-snapshot --delete-automated-backups --query DBInstance.DBInstanceStatus --output text 2> >(hide >&2)
  kubectl delete pod $pod -n database-setup --ignore-not-found
  note "temporary database is being deleted"
  echo "The folder private/ still holds the safety copy. Delete it yourself when you no longer need it."
  ;;
*) sed -n '2,7p' "$0"; exit 1 ;;
esac
