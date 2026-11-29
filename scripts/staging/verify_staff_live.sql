-- Checks migration 20261129100000 (Master panel: Go live as a host, and Featured lives) on STAGING with the real database, then rolls back.
-- Run through scripts/staging/verify_staff_live.sh. It acts as a real Master of the project (never a password: the session claims are set inside the transaction), makes its own host
-- account, starts a live for it, reads the publisher check, features / un-features it, and tries what an ordinary app user must NOT be able to do. Safe: ends in ROLLBACK.
begin;

create temp table res (n serial, step text, ok boolean, info text);
grant all on res to public;
grant all on res_n_seq to public;

do $$
declare
  master uuid := (select user_id from public.staff_roles where role = 'admin' order by user_id limit 1);
  h1 uuid := gen_random_uuid();
  stream uuid;
  msg text;
  uid bigint;
begin
  if master is null then
    insert into res(step, ok, info) values ('setup: a Master exists on staging', false, 'run scripts/staging/bootstrap.sh');
    return;
  end if;
  insert into auth.users (id, aud, role, email, raw_user_meta_data) values
    (h1, 'authenticated', 'authenticated', 'zz-smoke-live-h1@staging.sabalive.test', '{"name":"ZZ Live Host","username":"zz_live_h1"}');

  perform set_config('request.jwt.claim.sub', master::text, true);
  stream := public.admin_start_live(h1, '  ZZ staging check  ');
  insert into res(step, ok, info) values ('1 a Master starts a live for a host account', stream is not null, stream::text);
  insert into res(step, ok, info) values ('2 it is a running video live on MS cloud with a trimmed title',
    (select status = 'live' and mode = 'video' and rtc_provider = 'livekit' and title = 'ZZ staging check' and featured_rank is null and host_id = h1 from public.live_streams where id = stream), null);
  select host_agora_uid into uid from public.live_streams where id = stream;
  insert into res(step, ok, info) values ('3 the host uid is set (a stable number every phone works out the same way)', uid is not null and uid > 0 and uid <= 4294967295, uid::text);
  insert into res(step, ok, info) values ('4 the record of who started it names the Master', (select started_by = master from public.staff_live_sessions where stream_id = stream), null);
  insert into res(step, ok, info) values ('5 the publisher check answers with the host account', public.staff_live_publish_host(stream) = h1, null);
  perform public.admin_heartbeat_live(stream);
  insert into res(step, ok, info) values ('6 the panel heartbeat is accepted and keeps the live fresh', (select last_heartbeat_at > now() - interval '10 seconds' from public.live_streams where id = stream), null);
  perform public.admin_set_live_featured(stream, 3);
  insert into res(step, ok, info) values ('7 the live can be featured', (select featured_rank = 3 from public.live_streams where id = stream), null);
  begin
    perform public.admin_set_live_featured(stream, 1000);
    insert into res(step, ok, info) values ('8 an order above 999 is refused', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('8 an order above 999 is refused', true, sqlerrm);
  end;
  begin
    perform public.admin_start_live(h1, 'again');
    insert into res(step, ok, info) values ('9 a second live for an account that is already live is refused', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('9 a second live for an account that is already live is refused', true, sqlerrm);
  end;

  -- now as the ordinary app user (real role, real column grants)
  perform set_config('request.jwt.claim.sub', h1::text, true);
  set local role authenticated;
  begin
    update public.live_streams set featured_rank = 1 where id = stream;
    insert into res(step, ok, info) values ('10 an app user cannot write the featured order straight into the table', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('10 an app user cannot write the featured order straight into the table', true, sqlerrm);
  end;
  begin
    perform public.admin_start_live(h1, 'x');
    insert into res(step, ok, info) values ('11 an app user cannot start a panel live', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('11 an app user cannot start a panel live', true, sqlerrm);
  end;
  begin
    perform public.staff_live_publish_host(stream);
    insert into res(step, ok, info) values ('12 an app user cannot ask for a publisher', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('12 an app user cannot ask for a publisher', true, sqlerrm);
  end;
  select count(*) into uid from public.staff_live_sessions;
  insert into res(step, ok, info) values ('13 an app user sees no row of staff_live_sessions', uid = 0, uid::text);
  reset role;

  perform set_config('request.jwt.claim.sub', master::text, true);
  update public.live_streams set status = 'ended', ended_at = now() where id = stream;
  begin
    perform public.staff_live_publish_host(stream);
    insert into res(step, ok, info) values ('14 once the live has ended no publisher is given', false, 'accepted');
  exception when others then
    insert into res(step, ok, info) values ('14 once the live has ended no publisher is given', true, sqlerrm);
  end;
  insert into res(step, ok, info) values ('15 anon cannot execute the new functions',
    not has_function_privilege('anon', 'public.admin_start_live(uuid, text)', 'execute')
    and not has_function_privilege('anon', 'public.admin_set_live_featured(uuid, integer)', 'execute')
    and not has_function_privilege('anon', 'public.staff_live_publish_host(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.admin_heartbeat_live(uuid)', 'execute'), null);
end
$$;

select n, step, ok, info from res order by n;

rollback;
