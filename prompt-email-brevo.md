# Prompt: tutte le email di Ricontatta con Brevo

## Contesto
Ricontatta è una web app per agenzie e consulenti di viaggio.
- Utenti e dati sono su Supabase (autenticazione e database).
- Gli abbonamenti passano da Stripe: vedi `prompt-pagamenti-stripe.md`.
- L'app è in quattro lingue: italiano, inglese, spagnolo e tedesco.

Tutte le email che l'app invia devono partire da Brevo: autenticazione (conferma email, reset password, inviti), email dell'app, email dell'abbonamento e lista d'attesa. Nessuna email deve partire dal servizio integrato di Supabase o da Stripe.

## Regole fisse
- **Chiave API:** la chiave di Brevo (`BREVO_API_KEY`) sta solo lato server, nei secret delle Supabase Edge Functions. Mai nel codice che gira nel browser, mai nel repository.
- **Mittente:** un indirizzo sul dominio di Ricontatta verificato in Brevo, con SPF, DKIM e DMARC configurati. Per esempio `noreply@<dominio>` come mittente e `supporto@<dominio>` per le risposte. Non usare indirizzi Gmail né `vercel.app`.
- **Modalità di invio:** API transazionale di Brevo (`POST https://api.brevo.com/v3/smtp/email`) con template salvati in Brevo (`templateId` e `params`).
- **Template:** uno per ogni tipo di email e per ogni lingua. Gli ID stanno in un unico file di configurazione (per esempio `{ recovery: { it: 12, en: 13, es: 14, de: 15 } }`), non sparsi nel codice.
- **Lingua dell'email:** quella del profilo utente. Alla registrazione salvala in `user_metadata.lang`, prendendola dalla lingua della pagina. Se manca, usa l'italiano.
- **Tracciamento:** disattiva il tracciamento di aperture e clic nelle email di autenticazione.
- **Separazione dei contenuti:** le email transazionali non contengono promozioni. Le email di marketing si inviano solo a chi ha dato il consenso, con le campagne di Brevo.

## 1. Email di autenticazione (Supabase Auth tramite Brevo)

### L'hook
- Usa il **Send Email Hook** di Supabase (Auth Hooks): Supabase smette di inviare le email di autenticazione e chiama una Edge Function `send-auth-email`.
- La funzione deve:
  1. verificare la firma dell'hook con `SEND_EMAIL_HOOK_SECRET` (standard webhooks);
  2. leggere `user.email`, `user.user_metadata.lang` ed `email_data` (`token`, `token_hash`, `redirect_to`, `email_action_type`, `site_url`);
  3. costruire il link: `{SUPABASE_URL}/auth/v1/verify?token={token_hash}&type={email_action_type}&redirect_to={redirect_to}`;
  4. inviare l'email con Brevo usando il template giusto per tipo e lingua;
  5. se Brevo non risponde o dà errore, restituire un errore a Supabase, così l'utente vede che qualcosa non va. Non nascondere l'errore e scrivilo nei log.

### Tipi di email da gestire
- `signup`: conferma dell'indirizzo email.
- `recovery`: reimpostazione della password.
- `magiclink`: accesso con link.
- `invite`: invito di un collega nell'account dell'agenzia.
- `email_change`: cambio indirizzo. Se è attivo il cambio sicuro, l'email va sia al vecchio sia al nuovo indirizzo.
- `reauthentication`: codice di conferma per le operazioni sensibili.

### Pagine dell'app
- `/reimposta-password`: riceve il link del reset e permette di scegliere la nuova password con `supabase.auth.updateUser`.
- Dopo la conferma dell'email, l'utente arriva nell'app già collegato.

### Riserva
Solo se l'hook non è disponibile: si può usare l'SMTP personalizzato di Supabase con le credenziali SMTP di Brevo (`smtp-relay.brevo.com`, porta 587). In quel caso però i template restano in Supabase e in una sola lingua: preferisci l'hook.

## 2. Email dell'app e dell'abbonamento

### Funzione condivisa
Crea una funzione condivisa `sendEmail(tipo, destinatario, lingua, params, chiave)` usata da tutte le Edge Functions.
- Registra ogni invio nella tabella `email_log`. Colonne: `account_id`, `tipo`, `destinatario`, `lingua`, `chiave`, `brevo_message_id`, `stato`, `errore`, `created_at`.
- Usa `chiave` per non inviare due volte la stessa email. Per esempio `invoice_paid:<id fattura>` o `trial_7d:<account_id>`.

### Email da inviare
| Email | Quando parte |
|---|---|
| Benvenuto | Dopo la conferma dell'email. Contiene i giorni di prova e il link all'app. |
| Offerta fondatori | Alla registrazione di un fondatore (`is_founder`). Spiega i 90 giorni di prova e il prezzo bloccato. |
| Promemoria prova, 7 giorni prima | Controllo giornaliero (vedi sotto). |
| Promemoria prova, 1 giorno prima | Controllo giornaliero. |
| Prova scaduta | Controllo giornaliero. Spiega la sola lettura e contiene il link "Scegli il piano". |
| Abbonamento attivato | Evento Stripe `checkout.session.completed`. |
| Ricevuta di pagamento | Evento Stripe `invoice.paid`. Contiene i link `hosted_invoice_url` e `invoice_pdf` di Stripe. |
| Pagamento non riuscito | Evento Stripe `invoice.payment_failed`. Contiene il link per aggiornare il metodo di pagamento (Customer Portal o `hosted_invoice_url`). |
| Disdetta confermata | Eventi Stripe `customer.subscription.updated` con `cancel_at_period_end` e `customer.subscription.deleted`. Indica la data di fine accesso. |

### Controllo giornaliero dei promemoria
- Un job giornaliero (`pg_cron` più una Edge Function) trova gli account a cui inviare i promemoria della prova e li invia.
- Non inviare il promemoria interno se l'account ha già un abbonamento.
- Evita doppioni con l'evento Stripe `customer.subscription.trial_will_end`.

### Stripe
- Nel Dashboard di Stripe disattiva le email ai clienti (ricevute, pagamenti non riusciti, rinnovi, fine prova): devono arrivare solo da Brevo.
- Lascia attive le notifiche interne per l'amministratore.

## 3. Lista d'attesa
- La landing salva le iscrizioni nella tabella `waitlist` su Supabase, con nome, email, agenzia, canale, lingua, consenso e versione dell'informativa. Non modificare la landing.
- Per ogni nuova riga in `waitlist`, un Database Webhook su INSERT chiama una Edge Function che:
  - invia l'email di conferma dell'iscrizione nella lingua scelta;
  - se `consenso_privacy` è vero, aggiunge il contatto alla lista Brevo "Lista d'attesa" con gli attributi NOME, AGENZIA, CANALE, LINGUA e FONDATORE (vero per i primi 100 iscritti).
- Le email di lancio partono come campagne Brevo verso questa lista. Brevo gestisce le disiscrizioni.
- Prima di decidere, chiedimi se attivare il doppio consenso (double opt-in) di Brevo.

## 4. Template
- Crea i template in Brevo, oppure come file HTML nel repository da caricare con l'API di Brevo.
- Stile:
  - logo di Ricontatta, colore principale `#0E6B5C`, font di sistema;
  - un solo pulsante principale per email;
  - pie' di pagina con nome dell'azienda, indirizzo e link all'informativa privacy;
  - sempre anche la versione solo testo.
- Oggetti brevi e chiari, in quattro lingue.
- Elenco dei template da creare (tipo per lingua):
  - **autenticazione:** conferma email, reset password, accesso con link, invito, cambio email, codice di conferma;
  - **app e abbonamento:** benvenuto, fondatori, promemoria a 7 giorni, promemoria a 1 giorno, prova scaduta, abbonamento attivato, ricevuta, pagamento non riuscito, disdetta;
  - **lista d'attesa:** conferma dell'iscrizione.

## 5. Privacy
Prepara il testo da aggiungere all'informativa privacy (non modificare il file):
- Brevo (Sendinblue SAS, Parigi, Francia; dati nell'Unione europea) come responsabile del trattamento per l'invio delle email;
- quali email si inviano e su quale base giuridica: contratto per le transazionali, consenso per la lista d'attesa e il marketing.

## 6. Test

### Strumenti
- Durante lo sviluppo usa la modalità di prova di Brevo con l'intestazione `X-Sib-Sandbox: drop`: l'email viene validata ma non inviata. Attivala con la variabile `BREVO_SANDBOX=true`.
- Per le prove complete usa solo indirizzi del team.

### Scenari da provare
1. Registrazione e conferma email in ognuna delle 4 lingue.
2. Reset della password dall'inizio alla fine.
3. Cambio email.
4. Invito di un collega.
5. Iscrizione alla lista d'attesa: email di conferma e contatto nella lista Brevo.
6. Eventi Stripe in modalità test (per esempio `stripe trigger invoice.payment_failed`): parte l'email giusta.
7. Stessa email richiesta due volte: viene inviata una sola volta.
8. Chiave Brevo sbagliata: l'errore è visibile e finisce nei log.

### Verifiche sul dominio
- Controlla il punteggio su mail-tester.com: deve essere almeno 9 su 10.
- SPF, DKIM e DMARC devono risultare "pass".

### README
Spiega:
- le variabili d'ambiente;
- come attivare il Send Email Hook in Supabase;
- come aggiungere o modificare un template;
- come passare dalla modalità di prova all'invio reale.

## Cose che farò io (non farle tu)
- Creare l'account Brevo e firmare il DPA (accordo sul trattamento dei dati).
- Comprare il dominio e aggiungere i record DNS che Brevo indica.
- Creare la chiave API e inserirla nei secret di Supabase.
- Attivare il Send Email Hook nel pannello di Supabase.

## Prima di iniziare
Se non lo trovi nel progetto, chiedimi:
- il dominio e gli indirizzi del mittente;
- se attivare il doppio consenso per la lista d'attesa.
