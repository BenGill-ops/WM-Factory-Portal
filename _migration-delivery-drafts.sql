-- =============================================================================
-- Factory Portal — draft delivery runs (2 Dec 2026)
-- =============================================================================
-- Ben: "at the moment we are trying to plan our delivery schedule and before
-- its confirmed clients are getting notified and expecting it on that date."
--
-- Every delivery typed onto the board, and every drag between days while the
-- week was being worked out, reached the client portal as a booking and emailed
-- the client. Deliveries are now planned as DRAFTS and a manager confirms one
-- delivery, or a whole day, when the run is settled.
--
--   deliveries.tentative       true  = draft, the client has not been told this
--                              false = confirmed (the default, so anything that
--                                      inserts a delivery without saying so
--                                      behaves exactly as it always has)
--   deliveries.confirmed_date  the date the client was last told. Null until a
--                              delivery is first confirmed.
--
-- The rules are enforced HERE rather than in index.html, because a delivery's
-- date is changed from four different places on the page (two drag targets, the
-- list swap and the form) and a rule that lives in the page is a rule the next
-- drag handler forgets:
--
--   * Confirming (tentative true -> false) stamps confirmed_date.
--   * A CONFIRMED delivery moved to another day goes back to draft and keeps
--     the date the client was told. The client hears about the new date only
--     when it is confirmed again.
--   * Dragging it back onto the date the client was told confirms it again —
--     nothing changed as far as they are concerned, so nothing is sent.
--   * Completed and cancelled deliveries, and screens / site work, are never
--     drafts.
--
-- The client portal's delivery-ingest (v4) reads tentative + confirmed_date
-- from the webhook the existing deliveries_notify_client_portal trigger already
-- sends, and only ever shows the client the confirmed position.
--
-- Already applied to the live database through the Supabase connector. Kept
-- here as the record, and it is safe to run again.
-- =============================================================================

alter table deliveries add column if not exists confirmed_date text;

-- Everything already on the board has been through the old flow: the client
-- was told the day it was typed in. Record that, WITHOUT firing the webhook —
-- 350-odd rows changing at once must not reach the client portal as news.
alter table deliveries disable trigger deliveries_notify_client_portal;
update deliveries set tentative = false where tentative is null;
update deliveries set confirmed_date = scheduled_date
 where confirmed_date is null and tentative = false;
alter table deliveries enable trigger deliveries_notify_client_portal;

create or replace function public.deliveries_draft_rules()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  new.tentative := coalesce(new.tentative, false);

  -- Only real, still-to-happen deliveries can be drafts.
  if coalesce(new.work_type, 'DEL') <> 'DEL'
     or coalesce(new.status, 'Scheduled') in ('Completed', 'Cancelled') then
    new.tentative := false;
  end if;

  if tg_op = 'INSERT' then
    if not new.tentative then new.confirmed_date := new.scheduled_date; end if;
    return new;
  end if;

  -- Confirming: this is the date the client is now told.
  if coalesce(old.tentative, false) and not new.tentative then
    if coalesce(new.status, 'Scheduled') not in ('Cancelled') then
      new.confirmed_date := new.scheduled_date;
    end if;
    return new;
  end if;

  -- A confirmed delivery moved to another day: back to draft, remembering
  -- what the client was told.
  if not coalesce(old.tentative, false) and not new.tentative
     and new.scheduled_date is distinct from old.scheduled_date
     and coalesce(new.work_type, 'DEL') = 'DEL'
     and coalesce(new.status, 'Scheduled') not in ('Completed', 'Cancelled') then
    new.confirmed_date := coalesce(old.confirmed_date, old.scheduled_date);
    new.tentative := true;
    return new;
  end if;

  -- A draft dragged back onto the date the client was told: nothing has
  -- changed for them, so it is simply confirmed again.
  if new.tentative
     and new.confirmed_date is not null
     and new.scheduled_date = new.confirmed_date
     and new.scheduled_date is distinct from old.scheduled_date then
    new.tentative := false;
  end if;

  return new;
end;
$function$;

drop trigger if exists deliveries_draft_rules on deliveries;
create trigger deliveries_draft_rules
  before insert or update on deliveries
  for each row execute function public.deliveries_draft_rules();
