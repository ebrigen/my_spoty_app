# Studio: libreria di campioni e mix

Stato: bozza da approvare. Data: 2026-12-12.

## Intento e perché

L'utente ascolta musica nell'app (brani scaricati da YouTube tramite il server). Vuole poter **conservare i pezzi significativi dei brani che gli piacciono**, come un giro di basso o due battute di batteria, per **riutilizzarli e mescolarli**. Il risultato di un mix deve diventare **una canzone nuova da scaricare sul telefono**, come le altre.

Generare musica nuova con l'AI è un desiderio, ma viene dopo: in questa prima versione Studio è uno strumento per prelevare, conservare e mescolare, non per inventare.

Parole dell'utente (sintesi fedele): "salvare degli elementi della canzone che mi piacciono, in modo da poterli riutilizzare e mixare"; "sample significativo"; i brani su cui lavora devono stare **sul suo server in modo persistente**, e a lavoro finito vanno cancellati, mentre il server **resta la libreria dei campioni recuperati con i metadati associati**.

## Obiettivi

- Portare un brano in Studio dall'app, inviando solo l'**id del video YouTube**.
- Separare il brano in quattro parti: batteria, basso, voce, altro.
- Scegliere **a mano** un campione: parte + inizio e fine, con il taglio **agganciato alle battute**.
- Salvare il campione in una **libreria sul server** con i metadati (tempo/BPM, tonalità, brano d'origine, parte, inizio e fine, nome, data).
- **Mescolare** più campioni in un mix; ascoltarlo mentre si regola il volume; salvarlo come canzone.
- Il mix finito si scarica sul telefono e compare nella libreria come un brano normale.
- A fine lavoro su un brano, "ho finito": il server cancella l'originale e le parti separate; i campioni restano.

## Non-obiettivi (per ora)

- Selezione dei campioni suggerita dal server (idea **B**) e a voce (idea **C**). Anche i **comandi vocali** per guidare il mix sono rimandati.
- Generare musica nuova con modelli generativi.
- Un editor audio completo: niente timeline lunga, effetti, automazioni.
- Condividere o pubblicare i risultati. Uso personale.
- Più utenti o account.

## Anti-obiettivi (sarebbe un fallimento anche se "funziona")

- Perdere i campioni cancellando un brano: la cancellazione tocca solo l'originale e le parti, mai i campioni.
- Mix che si sfasano dopo poche battute durante l'ascolto.
- Cancellare qualcosa senza che l'utente abbia visto cosa sparisce.
- Rovinare la riproduzione normale dell'app o i download esistenti.

## Vincoli

- **Il server GPU è un Linux con RTX 5080 (16 GB di VRAM) e 64 GB di RAM, oggi spento.** Una scheda di questa generazione (Blackwell) richiede driver NVIDIA 570 o più recenti, CUDA 12.8 e PyTorch 2.7 o più recente. Un lavoro sulla GPU alla volta.
- L'app e il server si raggiungono tramite **Tailscale** (HTTP, senza account: chiunque sulla rete privata dell'utente può usarlo). Accettato per uso personale.
- La separazione delle parti non è perfetta: restano tracce delle altre parti, di più nei brani densi. Funziona meglio con campioni brevi e puliti.
- L'audio da YouTube arriva già compresso (circa 128–160 kbps): la qualità finale non può superare la fonte.
- Il lettore attuale dell'app (`audioplayers`) non tiene più loop sincronizzati.
- Uso personale: i brani derivati da musica altrui non vanno pubblicati né distribuiti.

## Approcci considerati

### Dove vive il lavoro sul server

1. **Un solo server, lavori pesanti in processi separati.** Estende il server attuale (`my_spoty_server`). Un solo indirizzo, ma `main.py` cresce e Studio dipende dal server dei download.
2. **Un servizio Studio separato** sul Linux, con porta, database e librerie propri. Due indirizzi nell'app, ma ambienti separati e sviluppo indipendente. **Scelto dall'utente.** Motivo: le librerie pesanti per l'AI (PyTorch con CUDA) restano lontane dal server dei download, e Studio si prova da solo.

### Come si mescola

1. Mixer dal vivo sul telefono: adattare tempo e tonalità sul telefono è pesante e fragile.
2. Il server prepara il mix: l'app è semplice, ma non si ritocca mentre si ascolta.
3. **Misto** (scelta mia, vedi sotto): il server adatta ogni campione al tempo e alla tonalità del mix e lo restituisce pronto; il telefono lo suona in loop e regola i volumi dal vivo; alla fine il server renderizza il mix in MP3.

## Come funziona (decisioni dell'utente)

1. Dall'app si porta un brano in Studio: l'app manda l'**id del video** e il titolo. Nessun upload dell'audio.
2. Il server **riscarica l'audio da YouTube** a qualità alta (stereo, audio originale, senza passare per MP3), lo separa nelle quattro parti e lo tiene finché non si dice "ho finito".
3. L'utente sceglie la parte e trascina inizio e fine sulla forma d'onda (**opzione A**); il taglio si aggancia alle battute.
4. Il campione si salva nella libreria del server con i suoi metadati; il telefono la consulta e la ascolta dal server, anche fuori casa.
5. In un mix si sovrappongono campioni; il risultato è un MP3 stereo scaricabile come canzone normale.
6. "Ho finito con questo brano": dopo una conferma che elenca cosa viene cancellato, il server elimina originale e parti separate. I campioni e i loro metadati restano.

Schizzo della schermata principale (indicativo):

```
Studio        [In lavorazione] [Campioni] [Mix]
 Brano "Hello"                         ▸ Ho finito
   Parte: (Batteria) Basso  Voce  Altro
   ▁▂▅▇▅▃▂▁▂▅▇▇▅▃▂▁▂▅▇▅▃▂▁   ← trascina inizio e fine
   [▶ prova]  Salva campione: "giro di basso A"
 Mix: [batteria ▮▮▮▯] [basso ▮▮▯▯] [voce ▮▮▮▮]   ▶  Salva come canzone
```

## Scelte mie (da correggere)

- **Mixer dal vivo con campioni già adattati dal server** (approccio 3 sopra). Il tempo del mix è quello del primo campione scelto; gli altri vengono adattati. Tonalità: adattamento disponibile, **spento di default** perché degrada il suono.
- **Fino a 4 campioni** suonano insieme in un mix.
- **Lunghezza di un campione:** da 1 a 16 battute, al massimo circa 20 secondi.
- **Motore audio per il mixer:** una libreria diversa da `audioplayers`, per esempio `flutter_soloud`, usata **solo dentro Studio**.
- **Separazione:** modello Demucs (`htdemucs`) in quattro parti.
- **Metadati e file:** database SQLite; campioni e parti in FLAC (senza perdita); mix finali in MP3 stereo 192 kbps.
- **Analisi di tempo e tonalità** lato server con librerie standard (da scegliere in fase di piano).
- **Cartella del progetto:** `my_spoty_studio`, accanto a `my_spoty_server`.
- **Mix e brano nell'app:** il modello `Song` richiede oggi un indirizzo YouTube. Un mix non ne ha, quindi si aggiunge un campo di origine e l'indirizzo diventa facoltativo.
- **Conferma prima di cancellare** con elenco di cosa sparisce; nessuna cancellazione automatica.
- **Il mix resta sul server** finché l'utente non lo elimina, oltre alla copia scaricata.
- **Prima tappa:** una **prova scartabile** (download, separazione, ritaglio di un campione, mix in MP3) per sentire la qualità reale prima di costruire l'interfaccia. Si può fare sul Mac, più lenta, mentre il Linux è spento.
- **Qualità audio in Studio** (audio originale stereo → WAV → FLAC; mix a 192 kbps): proposta accettata nella conversazione, da riconfermare.

## Interfaccia del servizio (indicativa)

- `POST /songs` {video_id, title, artist}: avvia download e separazione. `GET /songs`, `GET /songs/{id}`: stato.
- `POST /songs/{id}/finish`: cancella originale e parti.
- `GET /songs/{id}/waveform?part=`: picchi per disegnare la forma d'onda.
- `POST /samples` {song_id, part, start, end}: ritaglia agganciando alle battute; restituisce il campione con BPM e tonalità. `GET /samples`, `GET /samples/{id}/audio`.
- `POST /mixes` {elementi con volume e ripetizioni, tempo, titolo}: renderizza; `GET /mixes/{id}` stato; `GET /mixes/{id}/download`.
- I lavori lunghi seguono lo stesso schema già usato per i download e per i testi: si avviano, si controlla lo stato a intervalli, si recupera il risultato.

## Rischi

- Il Linux è spento e il software per la RTX 5080 può richiedere tentativi di installazione.
- Qualità della separazione sui brani densi.
- Sincronia dei loop sul telefono: da verificare presto con il motore scelto.
- Spazio su disco: circa 150 MB per brano in lavorazione (quattro parti senza perdita).

## Lasciato a chi costruisce

- Scelta delle librerie per tempo, tonalità, adattamento di tempo e tonalità, e aggancio alle battute.
- Struttura del database e della cartella dei file.
- Formato dei picchi della forma d'onda e schema esatto delle risposte.
- Politica degli errori e dei tentativi sui lavori lunghi.
- Avvio del servizio e backup della libreria.
