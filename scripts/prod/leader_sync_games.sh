#!/usr/bin/env bash
# PRODUCTION: reads the Leader company's PRODUCTION game list and puts it in the table `leader_games` (what the app lists once the switch `leader_games_enabled` is on).
#
#   scripts/prod/leader_sync_games.sh                       # DRY RUN: reads and checks the list, prints the games, changes nothing
#   LEADER_GAMES_CONFIRM=production scripts/prod/leader_sync_games.sh --apply
#   scripts/prod/leader_sync_games.sh <list address> [--apply]     # another list (still https on a company domain)
#
# Same rules as the staging script (scripts/staging/leader_sync_games.sh): a new game is added (visible), a game already there gets its name / title / version / addresses refreshed, and
# hidden, status, sort_order, image_url and uses_coins are never changed on a game that is already there; a game in the table but no longer in the list is only PRINTED. Every address must
# be https on a company domain (leadercc.com, quantum-nexus.net, cloudfront.net) or the whole run is refused: the app sends a player's login token to these addresses.
# It only writes the table `leader_games` (created by migration 20261117110000, which must be on production first: scripts/prod/promote_step.sh). It does NOT switch anything on:
# the games stay invisible to every app until `leader_games_enabled` is turned on. The pictures are part of the app (lib/data/leader_game_icons.dart).
set -euo pipefail
cd "$(dirname "$0")/../.."    # sabalive/
. scripts/lib/supabase_login.sh
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }
command -v python3 >/dev/null || { echo "python3 not found"; exit 2; }

APPLY=0; LIST="${LEADER_GAME_LIST_URL:-https://x7s0xuc3.leadercc.com/games/prod_game_list.json}"
for a in "$@"; do case "$a" in --apply) APPLY=1;; http*) LIST="$a";; *) echo "unknown option: $a"; exit 2;; esac; done
[ -z "${SUPABASE_WORKDIR:-}" ] || { echo "SUPABASE_WORKDIR is set (another project's link folder): unset it, this script is for production only"; exit 2; }
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
LINKED=$(cat supabase/.temp/project-ref 2>/dev/null || echo "")
[ -n "$PROD_REF" ] && [ "$LINKED" = "$PROD_REF" ] || { echo "STOP: this folder is linked to '${LINKED:-nothing}', not production ($PROD_REF)"; exit 1; }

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

jq -r '.[] | "  \(.gameId)  \(.name)"' "$TMPD/list.json"
if [ "$APPLY" -ne 1 ]; then
  echo "DRY RUN: nothing was written. To write: LEADER_GAMES_CONFIRM=production $0 --apply"
  exit 0
fi
[ "${LEADER_GAMES_CONFIRM:-}" = "production" ] || { echo "STOP: --apply needs LEADER_GAMES_CONFIRM=production typed on purpose"; exit 1; }
OUT=$(supabase db query --linked -o json -f "$TMPD/upsert.sql" 2>/dev/null | sed -n '/^{/,/^}/p')
[ -n "$OUT" ] || { echo "The production database did not answer (is migration 20261117110000 on production? scripts/prod/promote_step.sh 20261117110000)"; exit 1; }
echo "$OUT" | jq -r '.rows[0].report | "added: \(.added | join(", ") | if . == "" then "-" else . end)\nrefreshed: \(.refreshed | join(", ") | if . == "" then "-" else . end)\nin the table but not in the list (left as they are): \(.not_in_list | join(", ") | if . == "" then "-" else . end)"'
echo "OK. The games stay hidden from every app until leader_games_enabled is turned on."
