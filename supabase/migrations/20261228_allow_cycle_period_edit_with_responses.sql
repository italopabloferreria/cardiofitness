-- Permite ao RH ajustar ou prorrogar o periodo (start_date/end_date) de ciclos
-- que ja possuem respostas registradas, mantendo imutaveis os participantes/vinculos
-- e bloqueando intervalos que deixem respostas ja registradas fora das novas datas.

create or replace function public.validate_cycle_snapshot() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare p jsonb; seen uuid[] := '{}'; person_id uuid; snapshot_leader_id uuid;
begin
  if tg_op = 'UPDATE' and new.start_date = old.start_date and new.end_date = old.end_date and new.participants = old.participants then return new; end if;
  if tg_op = 'UPDATE' and exists (
    select 1 from public.evaluation_responses r join public.evaluations e on e.id = r.evaluation_id where e.cycle_id = new.id
  ) then
    if new.participants is distinct from old.participants then
      raise exception 'Cycle has results; participants cannot change' using errcode = '23514'; end if;
    if exists (
      select 1 from public.evaluation_responses r join public.evaluations e on e.id = r.evaluation_id
      where e.cycle_id = new.id
        and (r.submitted_at at time zone 'America/Sao_Paulo')::date not between new.start_date and new.end_date
    ) then
      raise exception 'Cycle period excludes existing responses' using errcode = '23514'; end if;
    return new;
  end if;
  if tg_op = 'UPDATE' and new.participants = old.participants then return new; end if;
  if jsonb_typeof(new.participants) <> 'array' or jsonb_array_length(new.participants) not between 1 and 5000 then
    raise exception 'Invalid participants' using errcode = '23514'; end if;
  for p in select value from jsonb_array_elements(new.participants) loop
    if jsonb_typeof(p) <> 'object' or not (p ? 'employeeId') or not (p ? 'leaderId') or (select count(*) from jsonb_object_keys(p)) <> 2 then
      raise exception 'Invalid participant snapshot' using errcode = '23514'; end if;
    person_id := (p->>'employeeId')::uuid;
    snapshot_leader_id := (p->>'leaderId')::uuid;
    if person_id is null or person_id = any(seen) or person_id = snapshot_leader_id then
      raise exception 'Duplicate or invalid participant' using errcode = '23514'; end if;
    seen := array_append(seen, person_id);
    perform 1 from public.employees where id = person_id and active for share;
    if not found then raise exception 'Participant must be active' using errcode = '23514'; end if;
    if snapshot_leader_id is not null then
      perform 1 from public.employees where id = snapshot_leader_id and active and is_leader for share;
      if not found then raise exception 'Snapshot leader must be active' using errcode = '23514'; end if;
    end if;
  end loop;
  return new;
end;
$$;

revoke all on function public.validate_cycle_snapshot() from public, anon, authenticated;
