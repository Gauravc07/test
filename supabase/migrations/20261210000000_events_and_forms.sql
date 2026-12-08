-- Online campaigns and offline events, and application forms that brands
-- build themselves. The database validates both the questions a brand
-- writes and every answer a creator sends, so the app can't skip a
-- required question or send the wrong kind of answer.

-------------------------------------------------------------------------------
-- Online or offline
-------------------------------------------------------------------------------

alter table public.campaigns
  add column format          text not null default 'online' check (format in ('online', 'offline')),
  add column event_venue     text check (char_length(event_venue) <= 160),
  add column event_address   text check (char_length(event_address) <= 400),
  add column event_city      text check (char_length(event_city) <= 80),
  add column event_starts_at timestamptz,
  add column event_ends_at   timestamptz,
  -- Dress code, what to bring, parking and so on.
  add column event_notes     text check (char_length(event_notes) <= 1000),
  add constraint campaigns_event_times_check
    check (event_ends_at is null or event_starts_at is null or event_ends_at > event_starts_at),
  -- A published offline event must say where and when. Drafts may be partial.
  add constraint campaigns_offline_details_check
    check (format = 'online' or status = 'draft'
           or (nullif(trim(event_venue), '') is not null
               and nullif(trim(event_city), '') is not null
               and event_starts_at is not null));

-------------------------------------------------------------------------------
-- Application forms
-------------------------------------------------------------------------------

-- [{ "id": "q1", "label": "...", "type": "short_text", "required": true,
--    "options": ["A", "B"] }]  (options only for the two choice types)
alter table public.campaigns
  add column application_questions jsonb not null default '[]'
    check (jsonb_typeof(application_questions) = 'array');

-- { "<question id>": <answer> }: text, number, boolean, or an array of
-- options for multiple choice.
alter table public.collaborations
  add column application_answers jsonb not null default '{}'
    check (jsonb_typeof(application_answers) = 'object');

grant insert (format, event_venue, event_address, event_city, event_starts_at,
              event_ends_at, event_notes, application_questions)
  on public.campaigns to authenticated;
grant update (format, event_venue, event_address, event_city, event_starts_at,
              event_ends_at, event_notes, application_questions)
  on public.campaigns to authenticated;
grant insert (application_answers) on public.collaborations to authenticated;

-- Raises a readable error if a brand's questions are malformed.
create function public.validate_application_questions(p_questions jsonb)
returns void
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_q      jsonb;
  v_type   text;
  v_label  text;
  v_ids    text[] := '{}';
  v_opts   jsonb;
  v_n      integer := 0;
begin
  if jsonb_typeof(p_questions) <> 'array' then
    raise exception 'Application questions must be a list.' using errcode = '22023';
  end if;
  if jsonb_array_length(p_questions) > 10 then
    raise exception 'Add at most 10 application questions.' using errcode = '22023';
  end if;
  for v_q in select * from jsonb_array_elements(p_questions) loop
    v_n := v_n + 1;
    v_type := v_q ->> 'type';
    v_label := trim(coalesce(v_q ->> 'label', ''));
    if coalesce(v_q ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$' then
      raise exception 'Question % has an invalid ID.', v_n using errcode = '22023';
    end if;
    if (v_q ->> 'id') = any (v_ids) then
      raise exception 'Two questions share the ID %.', v_q ->> 'id' using errcode = '22023';
    end if;
    v_ids := v_ids || (v_q ->> 'id');
    if char_length(v_label) not between 3 and 200 then
      raise exception 'Question % needs a label of 3 to 200 characters.', v_n using errcode = '22023';
    end if;
    if v_type is null or v_type not in
       ('short_text', 'long_text', 'single_choice', 'multi_choice', 'number', 'url', 'yes_no') then
      raise exception 'Question % has an unknown answer type.', v_n using errcode = '22023';
    end if;
    if v_q ? 'required' and jsonb_typeof(v_q -> 'required') <> 'boolean' then
      raise exception 'Question % must say whether it is required.', v_n using errcode = '22023';
    end if;
    v_opts := v_q -> 'options';
    if v_type in ('single_choice', 'multi_choice') then
      if v_opts is null or jsonb_typeof(v_opts) <> 'array'
         or jsonb_array_length(v_opts) not between 2 and 10
         or exists (select 1 from jsonb_array_elements(v_opts) o
                     where jsonb_typeof(o) <> 'string'
                        or char_length(trim(o #>> '{}')) not between 1 and 80)
         or (select count(distinct lower(trim(o #>> '{}'))) from jsonb_array_elements(v_opts) o)
            <> jsonb_array_length(v_opts) then
        raise exception 'Question % needs 2 to 10 different choices of up to 80 characters.', v_n
          using errcode = '22023';
      end if;
    elsif v_opts is not null and v_opts <> '[]'::jsonb then
      raise exception 'Only choice questions can have choices (question %).', v_n using errcode = '22023';
    end if;
  end loop;
end;
$$;

create function public.campaigns_questions_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform public.validate_application_questions(new.application_questions);
  return new;
end;
$$;

create trigger campaigns_questions_guard
  before insert or update of application_questions on public.campaigns
  for each row execute function public.campaigns_questions_guard();

-- Checks a creator's answers against the campaign's questions and returns
-- them cleaned: only known questions, trimmed text.
create function public.clean_application_answers(p_questions jsonb, p_answers jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_q      jsonb;
  v_id     text;
  v_type   text;
  v_label  text;
  v_a      jsonb;
  v_text   text;
  v_max    integer;
  v_out    jsonb := '{}';
begin
  if jsonb_typeof(coalesce(p_answers, '{}')) <> 'object' then
    raise exception 'Answers must be an object.' using errcode = '22023';
  end if;
  for v_q in select * from jsonb_array_elements(coalesce(p_questions, '[]')) loop
    v_id := v_q ->> 'id';
    v_type := v_q ->> 'type';
    v_label := v_q ->> 'label';
    v_a := p_answers -> v_id;
    -- Blank text and empty choice lists count as unanswered.
    if v_a is null or jsonb_typeof(v_a) = 'null'
       or (jsonb_typeof(v_a) = 'string' and trim(v_a #>> '{}') = '')
       or (jsonb_typeof(v_a) = 'array' and jsonb_array_length(v_a) = 0) then
      if coalesce((v_q ->> 'required')::boolean, false) then
        raise exception 'Please answer: %', v_label using errcode = '22023';
      end if;
      continue;
    end if;

    case v_type
      when 'short_text', 'long_text' then
        if jsonb_typeof(v_a) <> 'string' then
          raise exception 'Answer "%" with text.', v_label using errcode = '22023';
        end if;
        v_text := trim(v_a #>> '{}');
        v_max := 2000;
        if v_type = 'short_text' then v_max := 200; end if;
        if char_length(v_text) > v_max then
          raise exception 'Your answer to "%" is too long.', v_label using errcode = '22023';
        end if;
        v_out := v_out || jsonb_build_object(v_id, v_text);
      when 'number' then
        if jsonb_typeof(v_a) <> 'number' then
          raise exception 'Answer "%" with a number.', v_label using errcode = '22023';
        end if;
        v_out := v_out || jsonb_build_object(v_id, v_a);
      when 'url' then
        v_text := trim(coalesce(v_a #>> '{}', ''));
        if jsonb_typeof(v_a) <> 'string' or v_text !~* '^https://[^\s/]+\.[^\s]+$'
           or char_length(v_text) > 500 then
          raise exception 'Answer "%" with a full https:// link.', v_label using errcode = '22023';
        end if;
        v_out := v_out || jsonb_build_object(v_id, v_text);
      when 'yes_no' then
        if jsonb_typeof(v_a) <> 'boolean' then
          raise exception 'Answer "%" with yes or no.', v_label using errcode = '22023';
        end if;
        v_out := v_out || jsonb_build_object(v_id, v_a);
      when 'single_choice' then
        if jsonb_typeof(v_a) <> 'string' or not (v_q -> 'options') ? (v_a #>> '{}') then
          raise exception 'Pick one of the choices for "%".', v_label using errcode = '22023';
        end if;
        v_out := v_out || jsonb_build_object(v_id, v_a);
      when 'multi_choice' then
        if jsonb_typeof(v_a) <> 'array'
           or exists (select 1 from jsonb_array_elements(v_a) x
                       where jsonb_typeof(x) <> 'string' or not (v_q -> 'options') ? (x #>> '{}')) then
          raise exception 'Pick from the choices for "%".', v_label using errcode = '22023';
        end if;
        v_out := v_out || jsonb_build_object(v_id,
          (select jsonb_agg(distinct x) from jsonb_array_elements(v_a) x));
      else
        null;
    end case;
  end loop;
  return v_out;
end;
$$;

-- Creators answer when they apply; nobody edits answers afterwards.
create function public.collaborations_answers_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_questions jsonb;
begin
  if tg_op = 'UPDATE' then
    if new.application_answers is distinct from old.application_answers
       and auth.uid() is not null then
      raise exception 'Application answers can''t be changed after applying.' using errcode = '42501';
    end if;
    return new;
  end if;

  select application_questions into v_questions
    from public.campaigns where id = new.campaign_id;
  if new.status = 'applied' then
    new.application_answers := public.clean_application_answers(v_questions, new.application_answers);
  else
    -- Invited creators aren't asked the form.
    new.application_answers := '{}';
  end if;
  return new;
end;
$$;

create trigger collaborations_answers_guard
  before insert or update of application_answers on public.collaborations
  for each row execute function public.collaborations_answers_guard();

revoke execute on function public.campaigns_questions_guard(), public.collaborations_answers_guard()
  from public, anon, authenticated;
