-- Additive collection: no legacy tables altered. A shared secret link identifies
-- respondents by declared name, not independently authenticated identity.
-- Private capability functions intentionally support anon without auth.uid():
-- every public operation validates a 256-bit campaign/session capability.
begin;
create schema if not exists native_private;
revoke all on schema native_private from public;
grant usage on schema native_private to anon,authenticated;
create table public.native_cycles(id uuid primary key default gen_random_uuid(),name text not null check(length(btrim(name)) between 1 and 140),start_date date not null,end_date date not null,created_at timestamptz not null default now(),kinds jsonb not null check(jsonb_typeof(kinds)='array' and jsonb_array_length(kinds) between 1 and 4),participants jsonb not null check(jsonb_typeof(participants)='array' and jsonb_array_length(participants) between 1 and 5000),status text not null default 'open' check(status in ('open','closed')),check(start_date<=end_date and end_date-start_date<=366));
create table public.native_assignments(id uuid primary key default gen_random_uuid(),cycle_id uuid not null references public.native_cycles(id),kind text not null check(kind in ('leadership','leader_to_employee','team','self')),respondent_id uuid not null references public.employees(id),subject_id uuid not null references public.employees(id),subject_name text not null,department text not null,template_version text not null,questions jsonb not null check(jsonb_typeof(questions)='array' and jsonb_array_length(questions) between 1 and 100),unique(cycle_id,kind,respondent_id,subject_id));
create index native_assignment_scope on public.native_assignments(cycle_id,respondent_id);
create table public.native_submissions(id uuid primary key default gen_random_uuid(),assignment_id uuid not null unique references public.native_assignments(id),scores jsonb not null check(jsonb_typeof(scores)='object'),submitted_at timestamptz not null default now());
create table native_private.campaign_links(cycle_id uuid primary key references public.native_cycles(id),hash text not null unique check(hash~'^[a-f0-9]{64}$'));
create table native_private.sessions(hash text primary key check(hash~'^[a-f0-9]{64}$'),cycle_id uuid not null references public.native_cycles(id),respondent_id uuid not null references public.employees(id),expires_at timestamptz not null,created_at timestamptz not null default now());
create index native_session_cycle on native_private.sessions(cycle_id);
create table native_private.audit_events(id uuid primary key default gen_random_uuid(),actor_id uuid,action text not null,cycle_id uuid references public.native_cycles(id),created_at timestamptz not null default now());
alter table public.native_cycles enable row level security;
alter table public.native_assignments enable row level security;
alter table public.native_submissions enable row level security;
alter table native_private.campaign_links enable row level security;
alter table native_private.sessions enable row level security;
alter table native_private.audit_events enable row level security;
revoke all on public.native_cycles,public.native_assignments,public.native_submissions from anon,authenticated;
revoke all on all tables in schema native_private from public,anon,authenticated;
grant select on public.native_cycles,public.native_assignments,public.native_submissions to authenticated;
create policy native_cycles_rh on public.native_cycles for select to authenticated using(exists(select 1 from public.rh_users where user_id=(select auth.uid())) and not public.password_change_required());
create policy native_assignments_rh on public.native_assignments for select to authenticated using(exists(select 1 from public.rh_users where user_id=(select auth.uid())) and not public.password_change_required());
create policy native_submissions_rh on public.native_submissions for select to authenticated using(exists(select 1 from public.rh_users where user_id=(select auth.uid())) and not public.password_change_required());
create function native_private.create_cycle(p_cycle jsonb,p_assignments jsonb,p_hash text) returns uuid language plpgsql security definer set search_path='' as $$
declare cid uuid; ids uuid[]; a jsonb; q jsonb; k text; r public.employees; s public.employees;
begin
 if auth.uid() is null or not exists(select 1 from public.rh_users where user_id=auth.uid()) or public.password_change_required() then raise exception 'RH required' using errcode='42501'; end if;
 if jsonb_typeof(p_cycle->'participantIds') is distinct from 'array' or jsonb_array_length(p_cycle->'participantIds') not between 1 and 5000 then raise exception 'Participants required' using errcode='23514'; end if;
 select array_agg(value::uuid) into ids from jsonb_array_elements_text(p_cycle->'participantIds');
 if cardinality(ids)<>(select count(distinct x) from unnest(ids) x) then raise exception 'Duplicate participants' using errcode='23514'; end if;
 perform 1 from public.employees where id=any(ids) and active for share;
 if (select count(*) from public.employees where id=any(ids) and active)<>cardinality(ids) then raise exception 'Inactive participant' using errcode='23514'; end if;
 if jsonb_typeof(p_cycle->'kinds') is distinct from 'array' or jsonb_array_length(p_cycle->'kinds') not between 1 and 4 then raise exception 'Kinds required' using errcode='23514'; end if;
 for k in select value from jsonb_array_elements_text(p_cycle->'kinds') loop if k not in ('leadership','leader_to_employee','team','self') then raise exception 'Invalid kind' using errcode='23514'; end if; end loop;
 if jsonb_typeof(p_assignments) is distinct from 'array' or jsonb_array_length(p_assignments) not between 1 and 100000 then raise exception 'Assignments required' using errcode='23514'; end if;
 insert into public.native_cycles(name,start_date,end_date,kinds,participants) select p_cycle->>'name',(p_cycle->>'startDate')::date,(p_cycle->>'endDate')::date,p_cycle->'kinds',jsonb_agg(jsonb_build_object('id',e.id,'name',e.name,'department',e.department,'leaderId',e.leader_id,'isLeader',e.is_leader) order by e.name) from public.employees e where e.id=any(ids) returning id into cid;
 for a in select value from jsonb_array_elements(p_assignments) loop
  select * into r from public.employees where id=(a->>'respondentId')::uuid and active for share;
  select * into s from public.employees where id=(a->>'subjectId')::uuid and active for share;
  k:=a->>'kind';
  if r.id is null or s.id is null or not(r.id=any(ids)) or not(p_cycle->'kinds' ? k) then raise exception 'Invalid assignment' using errcode='23514'; end if;
  if not(case k when 'leadership' then not r.is_leader and s.is_leader and r.leader_id=s.id when 'leader_to_employee' then r.is_leader and not s.is_leader and s.leader_id=r.id and s.id=any(ids) when 'team' then not r.is_leader and not s.is_leader and r.id<>s.id and r.department=s.department and s.id=any(ids) when 'self' then not r.is_leader and r.id=s.id else false end) then raise exception 'Ineligible assignment' using errcode='23514'; end if;
  if jsonb_typeof(a->'questions') is distinct from 'array' or jsonb_array_length(a->'questions') not between 1 and 100 then raise exception 'Invalid questions' using errcode='23514'; end if;
  for q in select value from jsonb_array_elements(a->'questions') loop
   if jsonb_typeof(q->'id') is distinct from 'string' or length(q->>'id') not between 1 and 100 or jsonb_typeof(q->'title') is distinct from 'string' or length(q->>'title') not between 1 and 1000 then raise exception 'Invalid question' using errcode='23514'; end if;
  end loop;
  if jsonb_array_length(a->'questions')<>(select count(distinct value->>'id') from jsonb_array_elements(a->'questions')) then raise exception 'Duplicate questions' using errcode='23514'; end if;
  insert into public.native_assignments(cycle_id,kind,respondent_id,subject_id,subject_name,department,template_version,questions) values(cid,k,r.id,s.id,s.name,s.department,a->>'templateVersion',a->'questions');
 end loop;
 insert into native_private.campaign_links values(cid,p_hash);
 insert into native_private.audit_events(actor_id,action,cycle_id) values(auth.uid(),'create_cycle',cid);
 return cid;
end; $$;
create function native_private.rotate_link(p_cycle uuid,p_hash text) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not exists(select 1 from public.rh_users where user_id=auth.uid()) or public.password_change_required() then raise exception 'RH required' using errcode='42501'; end if;
 update native_private.campaign_links set hash=p_hash where cycle_id=p_cycle;
 if not found then raise exception 'Cycle not found' using errcode='23514'; end if;
 delete from native_private.sessions where cycle_id=p_cycle;
 insert into native_private.audit_events(actor_id,action,cycle_id) values(auth.uid(),'rotate_link',p_cycle); return true;
end; $$;
create function native_private.campaign_for_link(p_hash text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c public.native_cycles; day date:=(now() at time zone 'America/Sao_Paulo')::date; people jsonb;
begin
 select n.* into c from public.native_cycles n join native_private.campaign_links l on l.cycle_id=n.id where l.hash=p_hash;
 if not found then raise exception 'Invalid link' using errcode='28000'; end if;
 if c.status='closed' or day>c.end_date then return jsonb_build_object('name',c.name,'status','closed','participants','[]'::jsonb); end if;
 if day<c.start_date then return jsonb_build_object('name',c.name,'status','scheduled','startDate',c.start_date,'endDate',c.end_date,'participants','[]'::jsonb); end if;
 select coalesce(jsonb_agg(p order by p->>'name'),'[]') into people from jsonb_array_elements(c.participants) p where exists(select 1 from public.native_assignments a join public.employees e on e.id=a.respondent_id and e.active where a.cycle_id=c.id and a.respondent_id=(p->>'id')::uuid);
 return jsonb_build_object('name',c.name,'status','open','startDate',c.start_date,'endDate',c.end_date,'participants',people);
end; $$;
create function native_private.begin_session(p_hash text,p_respondent uuid,p_session text) returns boolean language plpgsql security definer set search_path='' as $$
declare cid uuid; day date:=(now() at time zone 'America/Sao_Paulo')::date;
begin
 select c.id into cid from public.native_cycles c join native_private.campaign_links l on l.cycle_id=c.id where l.hash=p_hash and c.status='open' and day between c.start_date and c.end_date for share of c;
 if cid is null or not exists(select 1 from public.native_assignments a join public.employees e on e.id=a.respondent_id and e.active where a.cycle_id=cid and a.respondent_id=p_respondent) then raise exception 'Invalid participant or link' using errcode='28000'; end if;
 delete from native_private.sessions where expires_at<now();
 insert into native_private.sessions(hash,cycle_id,respondent_id,expires_at) values(p_session,cid,p_respondent,now()+interval '2 hours'); return true;
end; $$;
create function native_private.assignments_for_session(p_session text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare ss native_private.sessions; result jsonb; day date:=(now() at time zone 'America/Sao_Paulo')::date;
begin
 select s.* into ss from native_private.sessions s join public.employees e on e.id=s.respondent_id and e.active join public.native_cycles c on c.id=s.cycle_id and c.status='open' and day between c.start_date and c.end_date where s.hash=p_session and s.expires_at>now();
 if not found then raise exception 'Session expired' using errcode='28000'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'kind',a.kind,'subjectName',a.subject_name,'department',a.department,'questions',a.questions,'submittedAt',s.submitted_at) order by a.kind,a.subject_name),'[]') into result from public.native_assignments a left join public.native_submissions s on s.assignment_id=a.id where a.cycle_id=ss.cycle_id and a.respondent_id=ss.respondent_id; return result;
end; $$;
create function native_private.submit(p_session text,p_assignment uuid,p_scores jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare ss native_private.sessions; a public.native_assignments; c public.native_cycles; s public.native_submissions; q jsonb;
begin
 select session.* into ss from native_private.sessions session join public.employees e on e.id=session.respondent_id and e.active where hash=p_session and expires_at>now();
 if not found then raise exception 'Session expired' using errcode='28000'; end if;
 select * into a from public.native_assignments where id=p_assignment and respondent_id=ss.respondent_id and cycle_id=ss.cycle_id for update;
 if not found then raise exception 'Assignment unavailable' using errcode='42501'; end if;
 select * into c from public.native_cycles where id=a.cycle_id for share;
 if c.status<>'open' or (now() at time zone 'America/Sao_Paulo')::date not between c.start_date and c.end_date then raise exception 'Cycle closed' using errcode='23514'; end if;
 if p_scores is null or jsonb_typeof(p_scores)<>'object' then raise exception 'Invalid scores' using errcode='23514'; end if;
 if (select count(*) from jsonb_object_keys(p_scores))<>jsonb_array_length(a.questions) then raise exception 'Invalid questions' using errcode='23514'; end if;
 for q in select value from jsonb_array_elements(a.questions) loop
  if not(p_scores ? (q->>'id')) or jsonb_typeof(p_scores->(q->>'id'))<>'number' or (p_scores->>(q->>'id'))::numeric not in(1,2,3,4) then raise exception 'Invalid score' using errcode='23514'; end if;
 end loop;
 select * into s from public.native_submissions where assignment_id=a.id;
 if found then if s.scores<>p_scores then raise exception 'Already submitted' using errcode='23505'; end if; return jsonb_build_object('id',s.id,'submittedAt',s.submitted_at,'replayed',true); end if;
 insert into public.native_submissions(assignment_id,scores) values(a.id,p_scores) returning * into s; return jsonb_build_object('id',s.id,'submittedAt',s.submitted_at,'replayed',false);
end; $$;
create function native_private.revoke_session(p_session text) returns boolean language plpgsql security definer set search_path='' as $$begin delete from native_private.sessions where hash=p_session; return true;end;$$;
create function public.native_create_cycle(p_cycle jsonb,p_assignments jsonb,p_hash text) returns uuid language sql security invoker set search_path='' as $$select native_private.create_cycle(p_cycle,p_assignments,p_hash);$$;
create function public.native_rotate_link(p_cycle uuid,p_hash text) returns boolean language sql security invoker set search_path='' as $$select native_private.rotate_link(p_cycle,p_hash);$$;
create function public.native_campaign_link(p_hash text) returns jsonb language sql security invoker set search_path='' as $$select native_private.campaign_for_link(p_hash);$$;
create function public.native_begin_session(p_hash text,p_respondent uuid,p_session text) returns boolean language sql security invoker set search_path='' as $$select native_private.begin_session(p_hash,p_respondent,p_session);$$;
create function public.native_my_assignments(p_session text) returns jsonb language sql security invoker set search_path='' as $$select native_private.assignments_for_session(p_session);$$;
create function public.native_submit(p_session text,p_assignment uuid,p_scores jsonb) returns jsonb language sql security invoker set search_path='' as $$select native_private.submit(p_session,p_assignment,p_scores);$$;
create function public.native_revoke_session(p_session text) returns boolean language sql security invoker set search_path='' as $$select native_private.revoke_session(p_session);$$;
revoke all on all functions in schema native_private from public,anon,authenticated;
grant execute on function native_private.create_cycle(jsonb,jsonb,text),native_private.rotate_link(uuid,text) to authenticated;
grant execute on function native_private.campaign_for_link(text),native_private.begin_session(text,uuid,text),native_private.assignments_for_session(text),native_private.submit(text,uuid,jsonb),native_private.revoke_session(text) to anon,authenticated;
revoke all on function public.native_create_cycle(jsonb,jsonb,text),public.native_rotate_link(uuid,text),public.native_campaign_link(text),public.native_begin_session(text,uuid,text),public.native_my_assignments(text),public.native_submit(text,uuid,jsonb),public.native_revoke_session(text) from public,anon,authenticated;
grant execute on function public.native_create_cycle(jsonb,jsonb,text),public.native_rotate_link(uuid,text) to authenticated;
grant execute on function public.native_campaign_link(text),public.native_begin_session(text,uuid,text),public.native_my_assignments(text),public.native_submit(text,uuid,jsonb),public.native_revoke_session(text) to anon,authenticated;
commit;
