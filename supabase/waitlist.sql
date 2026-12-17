-- Lista d'attesa di Ricontatta
-- Da incollare una volta sola in Supabase: SQL Editor → New query → Run.
--
-- Chi visita la pagina può solo AGGIUNGERE un'iscrizione:
-- non può leggere, modificare o cancellare quelle degli altri.
-- Le iscrizioni le vedi tu nel Table Editor di Supabase.

create table public.waitlist (
  id                  bigint generated always as identity primary key,
  creato_il           timestamptz not null default now(),
  nome                text not null check (char_length(nome) between 1 and 100),
  email               text not null check (char_length(email) <= 254 and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  agenzia             text check (char_length(agenzia) <= 150),
  canale              text not null check (canale in ('whatsapp', 'instagram', 'email', 'telefono')),
  lingua              text not null check (lingua in ('it', 'en', 'es', 'de')),
  -- Consenso privacy: obbligatorio, con data e ora decise dal server (non dal browser).
  consenso_privacy    boolean not null check (consenso_privacy),
  consenso_privacy_il timestamptz not null default now(),
  -- Quale versione di privacy.html è stata accettata (la data dell'ultima modifica, es. 2026-12-16).
  versione_informativa text not null check (versione_informativa ~ '^\d{4}-\d{2}-\d{2}$')
);

-- Una sola iscrizione per email (maiuscole e minuscole contano come uguali).
create unique index waitlist_email_unica on public.waitlist (lower(email));

-- Sicurezza: tutto chiuso, poi si apre solo l'inserimento.
alter table public.waitlist enable row level security;

revoke all on public.waitlist from anon, authenticated;

-- Il visitatore può scrivere solo questi campi: id e date li mette il database.
grant insert (nome, email, agenzia, canale, lingua, consenso_privacy, versione_informativa)
  on public.waitlist to anon;

create policy "I visitatori possono iscriversi"
  on public.waitlist
  for insert
  to anon
  with check (true);
