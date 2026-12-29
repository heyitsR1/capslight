#!/bin/bash
# Runs capslight against a fake T3 Code database. Your light will blink; your real database is not touched.
set -euo pipefail
cd "$(dirname "$0")"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc main.swift -o "$T/capslight"
O=orchestration_v2_projection
scenario() { # name, SQL that happens while running, expected number of "light on"
  local db="$T/$1.sqlite" log="$T/$1.log"
  sqlite3 "$db" "create table ${O}_runs(run_id text primary key, thread_id, status);
    create table ${O}_threads(thread_id text primary key, title, payload_json);
    create table ${O}_runtime_requests(runtime_request_id text primary key, status);
    insert into ${O}_threads values('a','Main','{}'),('s','Sub','{\"lineage\":{\"relationshipToParent\":\"subagent\"}}');
    insert into ${O}_runs values('old','a','completed'),('main','a','running'),('sub','s','running');"
  CAPSLIGHT_DB="$db" CAPSLIGHT_APP=none "$T/capslight" > "$log" & local pid=$!
  sleep 1.5; sqlite3 "$db" "$2"; sleep 3; kill $pid; wait $pid || true
  local n; n=$(grep -c "light on" "$log" || true)
  if [ "$n" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1 (light on: $n, expected $3)"; cat "$log"; return 1; fi
}
pids=()
scenario finished    "update ${O}_runs set status='completed' where run_id='main'" 1 & pids+=($!)
scenario failed      "update ${O}_runs set status='failed' where run_id='main'" 1 & pids+=($!)
scenario question    "insert into ${O}_runtime_requests values('q','pending')" 1 & pids+=($!)
scenario stopped     "update ${O}_runs set status='interrupted' where run_id='main'" 0 & pids+=($!)
scenario subagent    "update ${O}_runs set status='completed' where run_id='sub'" 0 & pids+=($!)
scenario next-queued "update ${O}_runs set status='completed' where run_id='main'; insert into ${O}_runs values('next','a','queued')" 0 & pids+=($!)
scenario nothing     "select 1" 0 & pids+=($!)
bad=0; for p in "${pids[@]}"; do wait "$p" || bad=1; done; exit $bad
