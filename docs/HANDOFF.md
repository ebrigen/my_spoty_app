# Nota di ripresa (2026-12-12)

Per riprendere in una nuova sessione: leggi questo file, poi
`docs/superpowers/specs/2026-12-12-studio-design.md`.

## Dove siamo

- App: ramo `feature/ui-redesign-lyrics-downloads` (pull request **non** ancora aperta, su richiesta dell'utente).
- Server (`../my_spoty_server`, ramo `main`): già committato e inviato da un'altra sessione
  (`/prepare`, stato `error` in `/status`, `/lyrics`, worker Whisper con ripiego `faster-whisper` su Linux).

## Fatto nell'app (tutto committato e inviato)

- Nuova grafica (tema scuro, copertine, foto degli artisti con cache su disco, mini player, Now Playing).
- Home: saluto, continua ad ascoltare, ascoltati di recente, filtri, scorrimento per eliminare.
- Download: coda (2 alla volta) con annulla e riprova, il server prepara il file (`/prepare`, `/status`),
  ripresa dopo il riavvio, notifiche locali, cronologia delle operazioni.
- Impostazioni: **Test connection**, interruttori per i testi.
- Testi: da tag del file, LRCLIB, o **sincronizzati dall'audio dal server** (`/lyrics`), con ritardo regolabile per brano.
- Volume nella schermata Now Playing.

## Da fare / in sospeso

1. **Punto 2 del piano: spostare il server sul Linux con la RTX 5080.** Il PC era spento
   (in Tailscale appariva offline: `ebrig-system-product-name`). Serve driver NVIDIA 570+, CUDA 12.8+, PyTorch 2.7+.
   Le istruzioni per Ubuntu sono nel README del server (`deploy/my_spoty_server.service`).
2. **Server sul Mac:** va riavviato per avere `/prepare` e `/lyrics`:
   `./venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000` da `my_spoty_server`.
3. **Telefono:** in Impostazioni inserire `http://100.104.231.5:8000` (Mac su Tailscale), poi **Test connection**.
   L'ultima installazione sull'iPhone è andata a buon fine; se i testi sincronizzati non compaiono,
   il server probabilmente non è riavviato.
4. **Studio** (sotto) è nella fase di progetto: il documento è scritto ma **non ancora approvato**.
5. Aprire la pull request dell'app quando l'utente lo chiede.

## Studio: stato della progettazione (skill `superpowers:brainstorming`)

Il plugin Superpowers è installato (versione 7.1.0, ambito utente). Completati: domande, approcci, scelta
(servizio separato `my_spoty_studio`), documento di progettazione scritto.

Prossimi passi, in ordine:
1. Fare leggere il documento a una persona/agente "costruttore" (controllo del costruttore) e raccogliere
   solo le domande che richiedono una risposta dell'utente.
2. Far approvare il documento all'utente.
3. Invocare `superpowers:writing-plans` per il piano di costruzione; prima tappa: prova scartabile
   (download, separazione, ritaglio di un campione, mix in MP3), eseguibile sul Mac mentre il Linux è spento.

Decisioni già prese dall'utente: campioni brevi e significativi di una sola parte; selezione a mano (A) con
aggancio alle battute (B e C e i comandi vocali rimandati); brani in lavorazione persistenti sul server e
cancellati con "ho finito", campioni e metadati che restano; niente upload dal telefono (arriva solo l'id del
video, il server riscarica); il risultato di un mix è una canzone da scaricare; servizio Studio separato.
