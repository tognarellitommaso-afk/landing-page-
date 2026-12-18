# Prompt: abbonamenti di Ricontatta con Stripe Checkout (modalità test)

## Contesto
Ricontatta è una web app per agenzie e consulenti di viaggio. Raccoglie le richieste dei clienti incollate da chat ed email, crea la lista "Da ricontattare oggi" e prepara con l'AI i messaggi da inviare su WhatsApp, Instagram ed email.
Utenti e dati sono su Supabase (autenticazione e database).

Devi aggiungere gli abbonamenti a pagamento con Stripe, usando la pagina di pagamento esterna di Stripe (Stripe Checkout ospitato da Stripe). L'utente viene portato su checkout.stripe.com, paga e torna nell'app.

Lavora solo in modalità test (sandbox): chiavi `sk_test_` e `pk_test_`, nessun pagamento reale.

## Regole fisse
- Tutte le funzioni sono incluse in ogni piano: i piani cambiano solo per il numero di utenti. Non mettere limiti su funzioni, clienti, viaggi o uso dell'AI.
- Prezzi in euro, IVA esclusa.
- Le chiavi segrete (`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`) stanno solo lato server, in variabili d'ambiente. Mai nel codice che gira nel browser, mai nel repository.
- Lo stato dell'abbonamento nell'app si aggiorna solo dai webhook di Stripe, non dalla pagina di ritorno del Checkout.
- Non costruire una pagina di pagamento propria e non usare Stripe Elements: solo Checkout esterno e Customer Portal di Stripe.
- Non salvare mai dati delle carte.
- Non passare in modalità live.

## 1. Piani e prezzi da creare in Stripe (modalità test)

### Piano "Consulente": da 1 a 4 utenti
| Utenti | Mensile | Annuale (2 mesi gratis) |
|---|---|---|
| 1 | 35 € | 350 € |
| 2 | 45 € | 450 € |
| 3 | 55 € | 550 € |
| 4 | 65 € | 650 € |

Crealo come prezzo a quantità, dove la quantità è il numero di utenti (massimo 4):
- mensile: 25 € fissi più 10 € per utente, con i prezzi a scaglioni di Stripe (`tiers`, con `flat_amount` e `unit_amount`);
- annuale: 250 € fissi più 100 € per utente.

### Piano "Agenzia": fino a 5 utenti inclusi
- 85 € al mese oppure 850 € all'anno.
- Ogni utente oltre il quinto costa 12 € al mese oppure 120 € all'anno. È una seconda riga dello stesso abbonamento, con quantità modificabile.

### Come crearli
- Dai a ogni prezzo una `lookup_key`: `consulente_mensile`, `consulente_annuale`, `agenzia_mensile`, `agenzia_annuale`, `agenzia_utente_extra_mensile`, `agenzia_utente_extra_annuale`.
- L'app legge i prezzi tramite `lookup_key`, mai con ID scritti nel codice.
- Crea prodotti e prezzi con uno script che si può rilanciare senza creare doppioni (per esempio `scripts/stripe-setup`). Lo stesso script servirà per la modalità live.

### Benefici da mostrare nella pagina "Piani" dell'app (uguali alla landing)
- **Consulente:**
  - tutte le funzioni, clienti e viaggi illimitati;
  - WhatsApp, Instagram ed email;
  - AI inclusa, senza pacchetti a parte;
  - assistenza in italiano.
- **Agenzia** (etichetta "Il più conveniente per un team"):
  - fino a 5 utenti; ogni utente in più 12 € al mese;
  - tutto quello che c'è nel piano Consulente;
  - aiuto a trasferire clienti e preventivi.
- **Per tutti i piani:**
  - 30 giorni di prova gratis, senza carta;
  - soddisfatti o rimborsati entro 30 giorni dal primo pagamento;
  - disdetta con un clic, quando vuoi.

## 2. Prova gratuita di 30 giorni
- Alla registrazione l'account riceve 30 giorni di prova con tutte le funzioni, senza passare da Stripe e senza carta.
- Nell'app mostra un banner con i giorni rimasti e il pulsante "Scegli il piano".
- Invia un'email di promemoria 7 giorni e 1 giorno prima della scadenza, con Brevo (vedi `prompt-email-brevo.md`).
- Se la prova scade senza abbonamento, l'account passa in sola lettura: i dati restano, ma non si possono aggiungere richieste né preparare messaggi. Mostra l'invito a scegliere un piano. Nessun dato viene cancellato.
- Se l'utente si abbona durante la prova, non perde i giorni rimasti: passa a Stripe `subscription_data.trial_end` uguale alla fine della prova.

## 3. Offerta fondatori
- **A chi spetta:** ai primi 100 iscritti alla lista d'attesa, cioè la tabella `waitlist` su Supabase in ordine di iscrizione. Quando uno di loro si registra con la stessa email, segna l'account con `is_founder = true`.
- **2 mesi gratis in più:** la prova dura 90 giorni invece di 30.
- **Prezzo bloccato per sempre:** i fondatori usano prezzi Stripe dedicati, con gli stessi importi e la `lookup_key` con suffisso `_fondatori`. Questi prezzi non si modificano mai: se un giorno cambiano i prezzi pubblici, si creano prezzi nuovi e questi restano.
- **Trasferimento dei dati fatto da noi:** basta un'etichetta visibile nell'area di amministrazione, senza automazioni.

## 4. Flusso di pagamento con Stripe Checkout esterno

### Pagina "Piani" nell'app
- L'utente sceglie:
  - Consulente o Agenzia;
  - mensile o annuale;
  - il numero di utenti (Consulente da 1 a 4; Agenzia: utenti extra da 0 in su).
- La pagina mostra il totale, IVA esclusa.

### Pulsante "Continua al pagamento"
Chiama una funzione server (per esempio la Supabase Edge Function `create-checkout-session`), che:
- verifica che l'utente abbia fatto l'accesso e sia l'amministratore dell'account;
- crea lo Stripe Customer dell'account, o riusa quello esistente, e salva `stripe_customer_id`;
- crea una Checkout Session con:
  - `mode: subscription` e le righe d'ordine prese dalle `lookup_key`;
  - `locale` nella lingua dell'utente (it, en, es, de);
  - `automatic_tax` attivo, `billing_address_collection: required` e `tax_id_collection` attivo, per raccogliere la partita IVA;
  - `customer_update` per salvare nome e indirizzo sul cliente;
  - `allow_promotion_codes: true`;
  - `subscription_data.trial_end` se restano giorni di prova;
  - `client_reference_id` con l'id dell'account e `metadata` con account e piano;
  - `success_url`: `/abbonamento/ok?session_id={CHECKOUT_SESSION_ID}`;
  - `cancel_url`: `/piani`;
- restituisce l'indirizzo della sessione; il browser ci reindirizza l'utente.

### Pagina di ritorno
- Mostra "Pagamento ricevuto, stiamo attivando il tuo piano".
- Legge lo stato dal database, che si aggiorna con i webhook, controllandolo per qualche secondo.

### Metodi di pagamento
Carta e addebito diretto SEPA. Attivali dal Dashboard di Stripe e lascia a Stripe la scelta dei metodi da mostrare: non elencarli nel codice.

## 5. Webhook: funzione server `stripe-webhook`

### Ricezione
- Verifica la firma con `STRIPE_WEBHOOK_SECRET`.
- Rispondi subito con 2xx.
- Ignora gli eventi già elaborati, salvando `event.id`.

### Eventi da gestire
- `checkout.session.completed`
- `customer.subscription.created`, `customer.subscription.updated`, `customer.subscription.deleted`
- `invoice.paid`, `invoice.payment_failed`
- `customer.subscription.trial_will_end`

### Tabella `subscriptions` su Supabase
- Colonne: `account_id`, `stripe_customer_id`, `stripe_subscription_id`, `piano`, `intervallo`, `utenti_inclusi`, `utenti_extra`, `status`, `current_period_end`, `cancel_at_period_end`, `is_founder`.
- `status` può essere: trialing, active, past_due, canceled, unpaid.
- Sicurezza (RLS): l'utente legge solo l'abbonamento del proprio account; scrive solo il server.

### Accesso all'app in base allo stato
- **trialing o active:** accesso pieno.
- **past_due:** avviso nell'app e 7 giorni di tolleranza.
- **canceled o unpaid:** sola lettura.

### Limite utenti
L'account non può invitare più utenti di quelli pagati. Per aggiungerne si passa dalla pagina "Piani" o dal portale.

## 6. Gestione dell'abbonamento
- Pulsante "Gestisci abbonamento" che apre lo Stripe Customer Portal, tramite la funzione server `create-portal-session`.
- Configura il portale per:
  - cambiare piano e intervallo tra i prezzi dei due piani;
  - cambiare il numero di utenti;
  - aggiornare il metodo di pagamento;
  - scaricare le fatture;
  - disdire a fine periodo, chiedendo il motivo.
- Sui cambi di piano applica il calcolo proporzionale (proration).
- **Email ai clienti:** tutte le email (ricevute, pagamenti non riusciti, fine prova, disdetta) partono da Brevo, attivate dagli eventi del webhook (vedi `prompt-email-brevo.md`). Nel Dashboard di Stripe disattiva le email ai clienti.
- **Rimborso "soddisfatti o rimborsati":** si fa a mano dal Dashboard di Stripe. Nell'app basta spiegarlo nelle condizioni e nelle FAQ.
- **Fatturazione elettronica:** Stripe crea fatture e ricevute ma non le invia allo SDI. Per i clienti italiani servirà un servizio di fatturazione elettronica collegato all'evento `invoice.paid`. Lascia il punto di aggancio e un TODO, senza integrare nessun servizio.

## 7. Test in modalità sandbox (prima di dire che è finito)

### Strumenti
- Stripe CLI, con `stripe listen --forward-to <indirizzo del webhook>`, per ricevere i webhook in locale.
- Carte di test:
  - `4242 4242 4242 4242`: il pagamento va a buon fine;
  - `4000 0000 0000 0341`: la carta viene salvata ma i pagamenti successivi falliscono;
  - `4000 0025 0000 3155`: richiede la verifica 3D Secure.
- I test clock di Stripe, per simulare la fine della prova e i rinnovi.

### Scenari da provare
1. Consulente, 1 utente, mensile.
2. Consulente, 3 utenti, annuale.
3. Agenzia con 2 utenti extra.
4. Abbonamento fatto durante la prova: `trial_end` deve essere corretto.
5. Fondatore con prova di 90 giorni.
6. Pagamento fallito: lo stato diventa past_due.
7. Disdetta dal portale.
8. Passaggio da Consulente ad Agenzia.
9. Partita IVA inserita e IVA calcolata.

### README
Spiega:
- le variabili d'ambiente;
- come lanciare lo script dei prezzi;
- come passare in modalità live: nuove chiavi, nuovo endpoint dei webhook e script dei prezzi rilanciato in live.

## Prima di iniziare
Se non lo trovi nel progetto, chiedimi:
- con quale stack è fatta l'app;
- l'indirizzo dell'app.
