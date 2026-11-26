-- Turns the Leader games switch ON (owner, 2026-11-18: "turn the switches on so that users with this new apk test it out"): app_config.feature_flags.leader_games_enabled = true.
-- Only builds that contain the Leader games code read the switch and list the games (the Play app of 2026-11-14 and older APKs do not know it), and the games also need
-- feature_flags.games_enabled (already on). The other flags are kept as they are. The release-controls guard writes the usual 'app_release.changed' audit row.
-- NOTE: the `leader` Edge function and its LEADER_API_KEY secret must exist before a game can actually open (scripts/prod/setup_leader.sh); until then a game that is opened shows an error inside its own page.
-- Rollback: supabase/rollbacks/20261118120000_down.sql
update public.app_config
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"leader_games_enabled": true}'::jsonb
 where id;
