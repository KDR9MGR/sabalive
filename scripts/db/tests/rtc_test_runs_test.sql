-- Run with: scripts/db/replay_migrations.sh scripts/db/tests/rtc_test_runs_test.sql
-- Proves (20261111110000): a Super Admin and a Master WITH the Live Monitor permission can save and read stream-test runs; a Master without it, a Global Admin and an app user are
-- refused; nobody can write to the table directly; the checks refuse a wrong provider, a silly duration, 0 or 21 runs; a batch is removed only by whoever saved it or a Super Admin.
set time zone 'UTC';
insert into auth.users (id, email) values
  ('e1500000-0000-0000-0000-0000000000e1', 'master@x'), ('e2500000-0000-0000-0000-0000000000e2', 'super@x'), ('e3500000-0000-0000-0000-0000000000e3', 'global@x'),
  ('e4500000-0000-0000-0000-0000000000e4', 'master2@x'), ('a1500000-0000-0000-0000-000000000001', 'user@x');
insert into public.staff_roles (user_id, role, permissions) values
  ('e1500000-0000-0000-0000-0000000000e1', 'admin', '{"monitor_lives": true}'),     -- a Master WITH the Live Monitor permission
  ('e2500000-0000-0000-0000-0000000000e2', 'super_admin', '{}'),
  ('e3500000-0000-0000-0000-0000000000e3', 'global_admin', '{}'),                    -- a Global Admin without it
  ('e4500000-0000-0000-0000-0000000000e4', 'admin', '{}');                           -- a Master WITHOUT it

create temp table r (n serial, check_name text, ok boolean);
grant all on r to authenticated, anon;
grant usage, select on sequence r_n_seq to authenticated, anon;

set role authenticated;
select set_config('request.jwt.claim.sub', 'e1500000-0000-0000-0000-0000000000e1', false);   -- the Master with the permission
insert into r(check_name, ok) select '1 a Master with Live Monitor saves a batch of 2 runs (one per provider)',
  public.save_rtc_test_runs('[
    {"batch_id":"b1500000-0000-0000-0000-000000000001","provider":"agora","label":"  Mumbai wifi  ","network_type":"4g","user_agent":"UA","duration_s":30,"with_video":true,"ok":true,"metrics":{"rtt_ms":41,"delay_p50_ms":310}},
    {"batch_id":"b1500000-0000-0000-0000-000000000001","provider":"livekit","label":"Mumbai wifi","duration_s":30,"ok":false,"error":"timeout","metrics":{"rtt_ms":38}}
  ]'::jsonb) = 2;
insert into r(check_name, ok) select '2 and reads them back, the label trimmed, the missing network type empty, the failure kept with its error',
  (select count(*) = 2 and bool_or(provider = 'agora' and label = 'Mumbai wifi' and network_type = '4g' and (metrics ->> 'rtt_ms')::int = 41)
          and bool_or(provider = 'livekit' and ok = false and error = 'timeout' and network_type is null) from public.rtc_test_runs);
insert into r(check_name, ok) select '3 created_by is the caller (not what the page sends)', (select bool_and(created_by = 'e1500000-0000-0000-0000-0000000000e1') from public.rtc_test_runs);

do $$ begin
  begin insert into public.rtc_test_runs (batch_id, provider, duration_s, metrics) values (gen_random_uuid(), 'agora', 30, '{}');
    insert into r(check_name, ok) values ('4 nobody can insert into the table directly', false);
  exception when others then insert into r(check_name, ok) values ('4 nobody can insert into the table directly', sqlstate = '42501'); end;
  begin update public.rtc_test_runs set label = 'x'; insert into r(check_name, ok) values ('5 nor update it', (select count(*) from public.rtc_test_runs where label = 'x') = 0);
  exception when others then insert into r(check_name, ok) values ('5 nor update it', sqlstate = '42501'); end;
  begin delete from public.rtc_test_runs; insert into r(check_name, ok) values ('6 nor delete from it', (select count(*) from public.rtc_test_runs) = 2);
  exception when others then insert into r(check_name, ok) values ('6 nor delete from it', sqlstate = '42501'); end;
  begin perform public.save_rtc_test_runs('[{"batch_id":"b1500000-0000-0000-0000-000000000002","provider":"twilio","duration_s":30}]'::jsonb);
    insert into r(check_name, ok) values ('7 a provider that is not agora / livekit is refused', false);
  exception when others then insert into r(check_name, ok) values ('7 a provider that is not agora / livekit is refused', sqlstate = '23514'); end;
  begin perform public.save_rtc_test_runs('[{"batch_id":"b1500000-0000-0000-0000-000000000002","provider":"agora","duration_s":3}]'::jsonb);
    insert into r(check_name, ok) values ('8 a 3-second "test" is refused', false);
  exception when others then insert into r(check_name, ok) values ('8 a 3-second "test" is refused', sqlstate = '23514'); end;
  begin perform public.save_rtc_test_runs('[]'::jsonb);
    insert into r(check_name, ok) values ('9 zero runs are refused', false);
  exception when others then insert into r(check_name, ok) values ('9 zero runs are refused', sqlstate = '22023'); end;
  begin perform public.save_rtc_test_runs((select jsonb_agg(jsonb_build_object('batch_id', 'b1500000-0000-0000-0000-000000000003', 'provider', 'agora', 'duration_s', 30)) from generate_series(1, 21)));
    insert into r(check_name, ok) values ('10 21 runs at once are refused', false);
  exception when others then insert into r(check_name, ok) values ('10 21 runs at once are refused', sqlstate = '22023'); end;
  begin perform public.save_rtc_test_runs(('[{"batch_id":"b1500000-0000-0000-0000-000000000004","provider":"agora","duration_s":30,"metrics":{"x":"' || repeat('a', 21000) || '"}}]')::jsonb);
    insert into r(check_name, ok) values ('11 a huge metrics blob is refused', false);
  exception when others then insert into r(check_name, ok) values ('11 a huge metrics blob is refused', sqlstate = '23514'); end;
end $$;
insert into r(check_name, ok) select '12 the refused saves left nothing behind (still the 2 rows)', (select count(*) = 2 from public.rtc_test_runs);

-- the Master WITHOUT the permission, a Global Admin and an app user
select set_config('request.jwt.claim.sub', 'e4500000-0000-0000-0000-0000000000e4', false);
insert into r(check_name, ok) select '13 a Master without Live Monitor reads nothing', (select count(*) = 0 from public.rtc_test_runs);
do $$ begin
  begin perform public.save_rtc_test_runs('[{"batch_id":"b1500000-0000-0000-0000-000000000005","provider":"agora","duration_s":30}]'::jsonb);
    insert into r(check_name, ok) values ('14 and cannot save', false);
  exception when others then insert into r(check_name, ok) values ('14 and cannot save', sqlstate = '42501'); end;
end $$;
select set_config('request.jwt.claim.sub', 'e3500000-0000-0000-0000-0000000000e3', false);
insert into r(check_name, ok) select '15 a Global Admin without Live Monitor reads nothing', (select count(*) = 0 from public.rtc_test_runs);
do $$ begin
  begin perform public.save_rtc_test_runs('[{"batch_id":"b1500000-0000-0000-0000-000000000005","provider":"agora","duration_s":30}]'::jsonb);
    insert into r(check_name, ok) values ('16 and cannot save', false);
  exception when others then insert into r(check_name, ok) values ('16 and cannot save', sqlstate = '42501'); end;
end $$;
select set_config('request.jwt.claim.sub', 'a1500000-0000-0000-0000-000000000001', false);
insert into r(check_name, ok) select '17 an app user reads nothing', (select count(*) = 0 from public.rtc_test_runs);
do $$ begin
  begin perform public.delete_rtc_test_batch('b1500000-0000-0000-0000-000000000001');
    insert into r(check_name, ok) values ('18 an app user cannot remove a batch', false);
  exception when others then insert into r(check_name, ok) values ('18 an app user cannot remove a batch', sqlstate = '42501'); end;
end $$;

-- the Super Admin sees everything; the other Master cannot remove it, the Super Admin can
select set_config('request.jwt.claim.sub', 'e2500000-0000-0000-0000-0000000000e2', false);
insert into r(check_name, ok) select '19 a Super Admin reads the 2 runs', (select count(*) = 2 from public.rtc_test_runs);
select set_config('request.jwt.claim.sub', 'e1500000-0000-0000-0000-0000000000e1', false);
select public.save_rtc_test_runs('[{"batch_id":"b1500000-0000-0000-0000-000000000009","provider":"agora","duration_s":10}]'::jsonb);
select set_config('request.jwt.claim.sub', 'e2500000-0000-0000-0000-0000000000e2', false);
insert into r(check_name, ok) select '20 a Super Admin removes another person''s batch (1 row)', public.delete_rtc_test_batch('b1500000-0000-0000-0000-000000000009') = 1;
select set_config('request.jwt.claim.sub', 'e1500000-0000-0000-0000-0000000000e1', false);
insert into r(check_name, ok) select '21 the Master removes their own batch (2 rows)', public.delete_rtc_test_batch('b1500000-0000-0000-0000-000000000001') = 2;
insert into r(check_name, ok) select '22 removing a batch that is not there is 0, not an error', public.delete_rtc_test_batch(gen_random_uuid()) = 0;
reset role;

insert into r(check_name, ok) select '23 the table is empty again', (select count(*) = 0 from public.rtc_test_runs);
insert into r(check_name, ok) select '24 anon has no access to the table or the functions',
  not has_table_privilege('anon', 'public.rtc_test_runs', 'select')
  and not has_function_privilege('anon', 'public.save_rtc_test_runs(jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.delete_rtc_test_batch(uuid)', 'execute');

select n, check_name, ok from r order by n;
select case when count(*) filter (where not ok) = 0 then ' ALL PASSED (' || count(*) || ' checks)' else ' FAILED: ' || count(*) filter (where not ok) || ' of ' || count(*) end as result from r;
