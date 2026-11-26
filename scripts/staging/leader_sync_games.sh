#!/usr/bin/env bash
# STAGING ONLY (never production). Reads the Leader company's game list (their "Game List Address" JSON) and puts it in the staging table `leader_games`, which the app lists.
#
#   scripts/staging/leader_sync_games.sh                      # the test list they gave us (https://sg-test.leadercc.com/sabalive_games/test_game_list.json)
#   scripts/staging/leader_sync_games.sh <list address>       # another list
#
# What it does: a new game is added (visible), a game already there gets its name / title / version / addresses refreshed. What it NEVER changes on a game that is already there: hidden,
# status, sort_order, image_url, uses_coins (those are ours to choose). A game that is in the table but no longer in the list is only PRINTED, never removed.
# Every address must be https and on a company domain (leadercc.com, quantum-nexus.net, cloudfront.net) or the whole run is refused: the app sends a player's login token to these addresses.
# Needs the migration 20261117110000 on staging first: scripts/staging/db_push.sh --apply.
set -euo pipefail
cd "$(dirname "$0")/../.."
. scripts/lib/supabase_login.sh
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }
command -v python3 >/dev/null || { echo "python3 not found"; exit 2; }

LIST="${1:-${LEADER_GAME_LIST_URL:-https://sg-test.leadercc.com/sabalive_games/test_game_list.json}}"
ENV_FILE="${STAGING_ENV_FILE:-$HOME/sabalive-secrets/staging.env}"
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE. See docs/STAGING.md."; exit 2; }
set -a; . "$ENV_FILE"; set +a
: "${STAGING_REF:?}"
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
if [ "$STAGING_REF" = "$PROD_REF" ] || [ "$STAGING_REF" = "$(cat supabase/.temp/project-ref 2>/dev/null)" ]; then echo "STAGING_REF is the production project. Refusing."; exit 2; fi
WORK="${STAGING_WORKDIR:-$HOME/.sabalive-staging-workdir}"
[ "$(cat "$WORK/supabase/.temp/project-ref" 2>/dev/null)" = "$STAGING_REF" ] || { echo "Run scripts/staging/db_push.sh --apply first (it links the staging folder)."; exit 2; }

TMPD=$(mktemp -d); trap 'rm -rf "$TMPD"' EXIT
curl -fsS -m 30 "$LIST" -o "$TMPD/list.json" || { echo "Could not read the list at $LIST"; exit 1; }

python3 -I - "$TMPD/list.json" "$TMPD/upsert.sql" <<'PY'
import json, re, sys
from urllib.parse import urlparse
src, out = sys.argv[1], sys.argv[2]
games = json.load(open(src))
if not isinstance(games, list) or not games:
    sys.exit("The list is empty or not a list.")
HOSTS = ("leadercc.com", "quantum-nexus.net", "cloudfront.net")
def host_ok(u):
    p = urlparse(u)
    h = (p.hostname or "").lower()
    return p.scheme == "https" and not p.username and any(h == d or h.endswith("." + d) for d in HOSTS)
def q(v):
    return "null" if v in (None, "") else "'" + str(v).replace("'", "''") + "'"
rows, ids = [], []
for g in games:
    gid = str(g.get("gameId", "")).strip()
    name = str(g.get("name", "")).strip()
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,40}", gid) or not (1 <= len(name) <= 80):
        sys.exit(f"Refused: a game has a bad id or name: {gid!r} {name!r}")
    urls = {k: g.get(k) for k in ("hd_url", "full_url", "half_url")}
    given = {k: v for k, v in urls.items() if v}
    if not given:
        sys.exit(f"Refused: game {gid} has no address")
    for k, v in given.items():
        if not host_ok(v):
            sys.exit(f"Refused: game {gid} {k} is not https on a company domain: {urlparse(v).netloc}")
    ver = g.get("ver")
    ver = int(ver) if isinstance(ver, int) or (isinstance(ver, str) and ver.isdigit()) else None
    ids.append(gid)
    rows.append("(%s, %s, %s, %s, %s, %s, %s, %d)" % (q(gid), q(name), q(g.get("title")), "null" if ver is None else ver, q(urls["hd_url"]), q(urls["full_url"]), q(urls["half_url"]), len(rows) + 1))
sql = (
    "with up as (\n"
    "  insert into public.leader_games (provider_game_id, name, title, ver, hd_url, full_url, half_url, sort_order) values\n  " + ",\n  ".join(rows) + "\n"
    "  on conflict (provider_game_id) do update set name = excluded.name, title = excluded.title, ver = excluded.ver,\n"
    "    hd_url = excluded.hd_url, full_url = excluded.full_url, half_url = excluded.half_url, updated_at = now()\n"
    "  returning provider_game_id, (xmax = 0) as added)\n"
    "select jsonb_build_object(\n"
    "  'added', (select coalesce(jsonb_agg(provider_game_id order by provider_game_id), '[]'::jsonb) from up where added),\n"
    "  'refreshed', (select coalesce(jsonb_agg(provider_game_id order by provider_game_id), '[]'::jsonb) from up where not added),\n"
    "  'not_in_list', (select coalesce(jsonb_agg(provider_game_id order by provider_game_id), '[]'::jsonb) from public.leader_games where provider_game_id <> all (array[" + ", ".join(q(i) for i in ids) + "]))\n"
    ") as report;\n"
)
open(out, "w").write(sql)
print(f"{len(rows)} games read, every address is https on a company domain")
PY

OUT=$(supabase --workdir "$WORK" db query --linked -o json -f "$TMPD/upsert.sql" 2>/dev/null | sed -n '/^{/,/^}/p')
[ -n "$OUT" ] || { echo "The staging database did not answer (is the migration 20261117110000 there? scripts/staging/db_push.sh)"; exit 1; }
echo "$OUT" | jq -r '.rows[0].report | "added: \(.added | join(", ") | if . == "" then "-" else . end)\nrefreshed: \(.refreshed | join(", ") | if . == "" then "-" else . end)\nin the table but not in the list (left as they are): \(.not_in_list | join(", ") | if . == "" then "-" else . end)"'
