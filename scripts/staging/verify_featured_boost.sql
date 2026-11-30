-- Checks migration 20261130110000 (featured lives stay on top in apps that sort by viewer_count) on STAGING with the real database, then rolls back.
-- Run through scripts/staging/verify_featured_boost.sh. It acts as a real Master of the project (never a password: the session claims are set inside the transaction), makes its own fake hosts,
-- viewers and running lives, features two of them, and reads the lives back the way the OLD app does (viewer_count desc, started_at desc). Safe: ends in ROLLBACK.
begin;

create temp table res (n serial, step text, ok boolean, info text);
grant all on res to public;
grant all on res_n_seq to public;

do $$
declare
  master uuid := (select user_id from public.staff_roles where role = 'admin' order by user_id limit 1);
  ha uuid := gen_random_uuid(); hb uuid := gen_random_uuid(); hc uuid := gen_random_uuid();
  la uuid := gen_random_uuid(); lb uuid := gen_random_uuid(); lc uuid := gen_random_uuid();
  vs uuid[] := '{}';
  v uuid;
  i integer;
  other_top integer;
  top2 uuid[];
  real_b integer;
begin
  if master is null then
    insert into res(step, ok, info) values ('setup: a Master exists on staging', false, 'run scripts/staging/bootstrap.sh');
    return;
  end if;
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values
    (ha, 'authenticated', 'authenticated', 'zz-smoke-boost-ha@staging.sabalive.test', '{"name":"ZZ Boost A","username":"zz_boost_ha"}'),
    (hb, 'authenticated', 'authenticated', 'zz-smoke-boost-hb@staging.sabalive.test', '{"name":"ZZ Boost B","username":"zz_boost_hb"}'),
    (hc, 'authenticated', 'authenticated', 'zz-smoke-boost-hc@staging.sabalive.test', '{"name":"ZZ Boost C","username":"zz_boost_hc"}');
  for i in 1..9 loop
    v := gen_random_uuid();
    vs := vs || v;
    insert into auth.users (id, aud, role, email, raw_user_meta_data) values
      (v, 'authenticated', 'authenticated', 'zz-smoke-boost-v' || i || '@staging.sabalive.test', jsonb_build_object('name', 'ZZ Viewer ' || i, 'username', 'zz_boost_v' || i));
  end loop;

  -- A: the organic live with 6 viewers; B: the live to feature at rank 1 with 1 viewer; C: rank 2 with none
  insert into public.live_streams (id, host_id, title, mode, status, started_at, last_heartbeat_at) values
    (la, ha, 'ZZ boost organic', 'audio', 'live', now() - interval '3 minutes', now()),
    (lb, hb, 'ZZ boost one', 'audio', 'live', now() - interval '2 minutes', now()),
    (lc, hc, 'ZZ boost two', 'video', 'live', now() - interval '1 minute', now());
  for i in 1..6 loop insert into public.live_stream_viewers (live_stream_id, viewer_id) values (la, vs[i]); end loop;
  insert into public.live_stream_viewers (live_stream_id, viewer_id) values (lb, vs[7]);
  insert into res(step, ok, info) values ('1 the viewer-count trigger counts the real audience (6, 1, 0), no lift yet',
    (select viewer_count = 6 and featured_boost = 0 from public.live_streams where id = la)
    and (select viewer_count = 1 and featured_boost = 0 from public.live_streams where id = lb)
    and (select viewer_count = 0 and featured_boost = 0 from public.live_streams where id = lc), null);

  perform set_config('request.jwt.claim.sub', master::text, true);
  perform public.admin_set_featured_boost(true, 200);
  perform public.admin_set_live_featured(lb, 1);
  perform public.admin_set_live_featured(lc, 2);
  select coalesce(max(viewer_count), 0) into other_top from public.live_streams where status = 'live' and featured_rank is null;
  insert into res(step, ok, info) values ('2 featuring lifts the two lives above the most watched live that is not featured, rank 1 above rank 2',
    (select viewer_count from public.live_streams where id = lb) > (select viewer_count from public.live_streams where id = lc)
    and (select viewer_count from public.live_streams where id = lc) > other_top,
    'shown ' || (select viewer_count from public.live_streams where id = lb) || ' / ' || (select viewer_count from public.live_streams where id = lc) || ' over ' || other_top);

  insert into res(step, ok, info) values ('2b with the minimum at 200 the lowest featured live shows at least 200 and the top one 201',
    (select viewer_count from public.live_streams where id = lc) >= 200 and (select viewer_count from public.live_streams where id = lb) >= (select viewer_count from public.live_streams where id = lc) + 1,
    'shown ' || (select viewer_count from public.live_streams where id = lb) || ' / ' || (select viewer_count from public.live_streams where id = lc));

  -- the OLD app's list: viewer_count desc, started_at desc (live_streams_controller.dart _fetchFromServer + the client sort)
  select array_agg(id order by viewer_count desc, started_at desc) into top2 from (
    select id, viewer_count, started_at from public.live_streams where status = 'live' order by viewer_count desc, started_at desc limit 2) t;
  insert into res(step, ok, info) values ('3 read the way the old app reads it, the two featured lives are the first two, in rank order', top2 = array[lb, lc], null);

  select count(*) into real_b from public.live_stream_viewers where live_stream_id = lb and left_at is null;
  insert into res(step, ok, info) values ('4 the real audience stays recoverable (shown - lift = 1 for the live with one viewer)',
    (select viewer_count - featured_boost from public.live_streams where id = lb) = real_b and real_b = 1, null);

  insert into public.live_stream_viewers (live_stream_id, viewer_id) values (lb, vs[8]);
  insert into res(step, ok, info) values ('5 a viewer joining the featured live keeps the lift (real 2 + the same lift)',
    (select viewer_count - featured_boost from public.live_streams where id = lb) = 2, null);

  perform public.refresh_featured_viewer_boosts();
  insert into res(step, ok, info) values ('6 the refresh (what the 30-second job runs) leaves a settled state alone',
    public.refresh_featured_viewer_boosts() = 0, null);

  insert into res(step, ok, info) values ('7 the 30-second job is scheduled', (select count(*) from cron.job where jobname = 'featured-viewer-boost') = 1, null);

  -- the ordinary app user (real role, real grants)
  perform set_config('request.jwt.claim.sub', hb::text, true);
  set local role authenticated;
  begin
    update public.live_streams set featured_boost = 999 where id = lb;
    insert into res(step, ok, info) values ('8 an app user cannot write the lift', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('8 an app user cannot write the lift', true, sqlerrm);
  end;
  begin
    perform public.refresh_featured_viewer_boosts();
    insert into res(step, ok, info) values ('9 an app user cannot run the refresh', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('9 an app user cannot run the refresh', true, sqlerrm);
  end;
  begin
    perform public.admin_set_featured_boost(false, 0);
    insert into res(step, ok, info) values ('9b an app user cannot change the setting', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('9b an app user cannot change the setting', true, sqlerrm);
  end;
  reset role;

  perform set_config('request.jwt.claim.sub', master::text, true);
  perform public.admin_set_live_featured(lb, null);
  insert into res(step, ok, info) values ('10 un-featuring gives the live its real audience back (2) and no lift',
    (select viewer_count = 2 and featured_boost = 0 from public.live_streams where id = lb), null);
  perform public.admin_set_featured_boost(false, 200);
  insert into res(step, ok, info) values ('10b Off removes every lift at once (the still featured live shows its real audience again) and keeps its place in the order',
    (select featured_boost = 0 and viewer_count = 0 and featured_rank = 2 from public.live_streams where id = lc) and (select count(*) from public.live_streams where featured_boost <> 0) = 0, null);
  perform public.admin_set_featured_boost(true, 200);
  update public.live_streams set status = 'ended', ended_at = now() where id = lc;
  perform public.refresh_featured_viewer_boosts();
  insert into res(step, ok, info) values ('11 a featured live that ended keeps no lift',
    (select viewer_count = 0 and featured_boost = 0 from public.live_streams where id = lc), null);
  insert into res(step, ok, info) values ('12 no live that is not featured (or ended) carries a lift',
    (select count(*) from public.live_streams where featured_boost <> 0 and (featured_rank is null or status <> 'live')) = 0, null);
  insert into res(step, ok, info) values ('13 anon cannot execute the refresh or the setting',
    not has_function_privilege('anon', 'public.refresh_featured_viewer_boosts()', 'execute')
    and not has_function_privilege('anon', 'public.admin_set_featured_boost(boolean, integer)', 'execute'), null);
  insert into res(step, ok, info) values ('14 the setting row exists', (select count(*) from public.featured_boost_settings) = 1, null);
end
$$;

select n, step, ok, info from res order by n;

rollback;
