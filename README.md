# Ricontatta – landing page

Questa cartella contiene la landing page di Ricontatta, pronta da aprire o da continuare con Claude Code.

## Vederla subito

Apri `index.html` con un doppio clic: si apre nel browser. Per vederla in un'altra lingua aggiungi in fondo all'indirizzo `?lang=en`, `?lang=es` o `?lang=de`, oppure usa il menu delle lingue in alto.

## Continuare con Claude Code

1. Estrai lo zip in una cartella.
2. Apri il terminale in quella cartella e avvia `claude`.
3. Claude Code legge da solo il file `CLAUDE.md`, con tutto il contesto: prezzi, decisioni prese, cose da fare.

Un buon primo messaggio da dargli:

> Leggi CLAUDE.md. Voglio che il modulo della lista d'attesa salvi davvero le iscrizioni: proponimi la soluzione più semplice (Supabase oppure un servizio come Tally), spiegami cosa devo creare io, poi collegalo. Dopo prepariamo la pubblicazione su Vercel.

## Cosa c'è dentro

- `index.html` – la pagina completa, in italiano, inglese, spagnolo e tedesco.
- `privacy.html` – l'informativa privacy, nelle stesse quattro lingue. Prima di pubblicarla compila i dati tra parentesi quadre negli oggetti `OWNER` e `PROVIDERS`, in cima allo script.
- `supabase/waitlist.sql` – lo script che crea la tabella delle iscrizioni.
- `CLAUDE.md` – il contesto e la lista delle cose da fare per Claude Code.
- `reference/Offerte.dc.html` – il file originale della tela di design, solo come riferimento.

## Da sapere

Il modulo della lista d'attesa salva le iscrizioni su **Supabase**, nel progetto "Ricontatta" (regione us-east-2, Stati Uniti). È già collegato: la tabella `waitlist` è stata creata con `supabase/waitlist.sql`, e URL e publishable key sono in `index.html`, in cima al secondo `<script>`. Non mettere mai lì la secret key né la service_role key.

Le iscrizioni le trovi in Supabase, in **Table Editor → waitlist**. Sul piano gratuito il progetto va in pausa dopo circa 7 giorni senza attività: se succede, riattivalo dalla dashboard.
