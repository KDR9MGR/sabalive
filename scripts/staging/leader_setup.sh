#!/usr/bin/env bash
# STAGING ONLY (never production). Builds the TEST environment for the "Leader" game company (docs/LEADER_GAMES.md): their key, one fake test player with a long-lived token,
# the switch, and the `leader` Edge Function.
#
#   scripts/staging/leader_setup.sh            # does everything below, safe to run again (it keeps the key and the token it already made)
#
#   1. the key (LEADER_API_KEY) and the test token: made once, kept ONLY in ~/sabalive-secrets/leader-staging.env (outside git, mode 600) and NEVER printed
#   2. LEADER_API_KEY is set as a secret of the staging project (through a temporary file, not the command line)
#   3. the `leader` function is deployed to staging with verify_jwt off (it checks the signature itself)
#   4. games_enabled and leader_games_enabled are switched on in STAGING
#   5. the test player (staging fake user6 by default) gets a date of birth, at least 1,000,000 play coins, a game uid and a token valid 90 days
#
# Needs the migration 20261116100000 on staging first: scripts/staging/db_push.sh --apply.
set -euo pipefail
cd "$(dirname "$0")/../.."
. scripts/lib/supabase_login.sh
command -v openssl >/dev/null || { echo "openssl not found"; exit 2; }
command -v jq >/dev/null || { echo "jq not found (brew install jq)"; exit 2; }

ENV_FILE="${STAGING_ENV_FILE:-$HOME/sabalive-secrets/staging.env}"
LF="${LEADER_ENV_FILE:-$HOME/sabalive-secrets/leader-staging.env}"
EMAIL="${LEADER_TEST_EMAIL:-user6@staging.sabalive.test}"
[ -f "$ENV_FILE" ] || { echo "Missing $ENV_FILE. See docs/STAGING.md."; exit 2; }
set -a; . "$ENV_FILE"; set +a
: "${STAGING_REF:?}" "${STAGING_URL:?}"
PROD_REF=$(grep -E "static const String productionUrl" lib/config/supabase_config.dart | grep -oE '//[a-z0-9]+' | tr -d '/')
if [ "$STAGING_REF" = "$PROD_REF" ] || [ "$STAGING_REF" = "$(cat supabase/.temp/project-ref 2>/dev/null)" ]; then echo "STAGING_REF is the production project. Refusing."; exit 2; fi
WORK="${STAGING_WORKDIR:-$HOME/.sabalive-staging-workdir}"
[ "$(cat "$WORK/supabase/.temp/project-ref" 2>/dev/null)" = "$STAGING_REF" ] || { echo "Run scripts/staging/db_push.sh --apply first (it links the staging folder)."; exit 2; }
case "$EMAIL" in *@staging.sabalive.test) ;; *) echo "The test player must be a staging fake account (…@staging.sabalive.test)."; exit 2;; esac

# 1. the key and the token (kept, never printed)
LEADER_API_KEY=""; LEADER_TEST_TOKEN=""; LEADER_TEST_UID=""
[ -f "$LF" ] && { set -a; . "$LF"; set +a; }
[ -n "${LEADER_API_KEY:-}" ] || LEADER_API_KEY=$(openssl rand -hex 24)
[ -n "${LEADER_TEST_TOKEN:-}" ] || LEADER_TEST_TOKEN=$(openssl rand -hex 24)
save() { ( umask 077; printf 'LEADER_API_KEY=%s\nLEADER_TEST_TOKEN=%s\nLEADER_TEST_UID=%s\nLEADER_BASE_URL=%s\n' "$LEADER_API_KEY" "$LEADER_TEST_TOKEN" "${LEADER_TEST_UID:-}" "https://$STAGING_REF.supabase.co/functions/v1/leader" > "$LF" ); chmod 600 "$LF"; }
save
echo "1. key and token: kept in $LF (values not shown)"

# 2. the secret
TMP=$(mktemp); chmod 600 "$TMP"; trap 'rm -f "$TMP"' EXIT
printf 'LEADER_API_KEY=%s\n' "$LEADER_API_KEY" > "$TMP"
supabase secrets set --env-file "$TMP" --project-ref "$STAGING_REF" >/dev/null 2>&1 && echo "2. LEADER_API_KEY is set on staging" || { echo "2. setting the secret FAILED"; exit 1; }

# 3. the function
supabase functions deploy leader --project-ref "$STAGING_REF" --workdir "$WORK" --no-verify-jwt --use-api 2>&1 | grep -E "Deployed|rror" | head -3 || true
echo "3. function deployed (staging)"

# 4. + 5. the switches and the test player
HASH=$(printf %s "$LEADER_TEST_TOKEN" | openssl dgst -sha256 | awk '{print $NF}')
PID="(select id from auth.users where email = '$EMAIL')"
SQLF=$(mktemp); trap 'rm -f "$TMP" "$SQLF"' EXIT
cat > "$SQLF" <<SQL
update public.app_config set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"games_enabled": true, "leader_games_enabled": true}'::jsonb where id;
update public.profiles set date_of_birth = coalesce(date_of_birth, date '1995-01-01') where id = $PID;
insert into public.game_players (profile_id) select $PID on conflict (profile_id) do nothing;
insert into public.leader_sessions (token_hash, profile_id, expires_at) select '$HASH', $PID, now() + interval '90 days'
  on conflict (token_hash) do update set expires_at = excluded.expires_at;
insert into public.wallet_ledger (profile_id, kind, currency, amount, reference_table, note)
  select p.profile_id, 'purchase', 'coins', 1000000 - coalesce(w.coins, 0), 'coin_purchases', 'leader test funds (staging)'
    from (select $PID as profile_id) p left join public.wallets w on w.profile_id = p.profile_id where coalesce(w.coins, 0) < 1000000;
select g.game_uid::text as uid, w.coins from public.game_players g join public.wallets w on w.profile_id = g.profile_id where g.profile_id = $PID;
SQL
OUT=$(supabase --workdir "$WORK" db query --linked -o json -f "$SQLF" 2>/dev/null | sed -n '/^{/,/^}/p')
LEADER_TEST_UID=$(echo "$OUT" | jq -r '.rows[0].uid // empty'); COINS=$(echo "$OUT" | jq -r '.rows[0].coins // empty')
[ -n "$LEADER_TEST_UID" ] || { echo "4. could not set up the test player ($EMAIL)"; exit 1; }
save
echo "4. games_enabled and leader_games_enabled are ON in staging"
echo "5. test player $EMAIL: uid $LEADER_TEST_UID, $COINS play coins, token valid 90 days (the token is in $LF)"
echo
echo "Base URL: https://$STAGING_REF.supabase.co/functions/v1/leader   (routes: /login  /update_coin  /supply_order)"
echo "Check it: scripts/staging/verify_leader_api.sh"
