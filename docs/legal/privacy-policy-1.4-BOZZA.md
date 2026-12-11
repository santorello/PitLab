# Informativa privacy — modifiche proposte per la versione 1.4 (BOZZA)

> **Da approvare da Giuseppe.** Non pubblicata: `privacy-policy.md` resta alla 1.3.
> Dopo l'approvazione: applicare le modifiche a `privacy-policy.md`, portare
> versione e data a 1.4 (righe 3-4 e 294-295), rigenerare le pagine con
> `python tools/build_legal_pages.py` e registrare la versione dove serve
> (consent-register). Motivo: dal 2026-11-30 i gestori di pista vedono i nomi
> di chi segnala l'arrivo o si iscrive a un evento, e possono ricevere un
> riepilogo email serale.

## § 3.4 Dati di utilizzo del servizio — aggiungere due voci

- Iscrizioni agli eventi delle piste (evento e scelta: partecipo / forse / annullata)
- Preferenza per il riepilogo email dei gestori di pista (attivo / disattivato)

## § 6 Privacy by default — sostituire l'ultima voce

Prima:
> - I check-in "Sto arrivando" sono visibili agli utenti autenticati per la giornata corrente.

Dopo:
> - Per i check-in "Sto arrivando" e le iscrizioni agli eventi gli altri utenti vedono solo il numero complessivo. Il nome scelto per il profilo di chi si segnala o si iscrive è visibile soltanto ai gestori di quella pista, che lo usano per organizzare la giornata o l'evento.

## § 7 Sub-responsabili — riga Resend, colonna "Finalità"

Aggiungere in coda:
> …e, per i gestori di pista, un riepilogo email serale con gli arrivi del giorno e le nuove iscrizioni agli eventi (disattivabile da Gestione o dal link presente in ogni email).

## § 9 Periodi di conservazione — nuove righe

| Iscrizioni agli eventi | Finché l'evento resta pubblicato; cancellate con l'evento o con l'account |
| Preferenza riepilogo email | Per tutta la durata dell'account; cancellata con l'account |

## Base giuridica (nessuna modifica necessaria)

Vedere i nomi è funzionale al servizio richiesto dall'utente (segnalare la
propria presenza o iscriversi a un evento organizzato dal gestore): esecuzione
del servizio, art. 6 §1 lett. b GDPR, come per gli altri dati del § 4.
L'email ai gestori è una comunicazione di servizio sulla pista che gestiscono,
non promozionale, ed è disattivabile in ogni momento.
