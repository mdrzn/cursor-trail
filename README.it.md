# <a href="https://github.com/mdrzn/cursor-trail/releases"><img align="right" height="20" src="https://img.shields.io/github/downloads/mdrzn/cursor-trail/total?color=2ea44f" alt="Download delle release"></a> <a href="README.it.md" title="Italiano"><img align="right" width="22" height="22" src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ee-1f1f9.png?v8" alt="IT"></a><a href="README.md" title="English"><img align="right" width="22" height="22" src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ec-1f1e7.png?v8" alt="EN"></a>&nbsp; CursorTrail

CursorTrail aggiunge al puntatore di macOS sfocatura di movimento, cursori fantasma, scie che sfumano e indicatori di clic.

**[Scarica CursorTrail per Mac](https://github.com/mdrzn/cursor-trail/releases/latest/download/CursorTrail.zip)** · macOS 14+ · Apple Silicon e Intel

<table>
<tr><td width="43%" align="center">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/palette-dark.png"><img src="docs/palette-light.png" width="100%" alt="Controlli di CursorTrail nella barra dei menu con anteprima in tempo reale"></picture>
</td><td width="57%" align="center">
<strong>Sfocatura del movimento</strong><br>
<img src="docs/motion.gif" width="100%" alt="La sfocatura segue la traiettoria del puntatore"><br>
<strong>Indicatori di click</strong><br>
<img src="docs/clicks.gif" width="100%" alt="Alone e impulsi per clic sinistro, destro e doppio clic">
</td></tr>
</table>

| Fantasma | Linea |
|---|---|
| ![Fantasma](docs/fantasmi.gif) | ![Linea](docs/linea.gif) |
| **Fantasmi colorati** | **Arcobaleno animato** |
| ![Fantasmi colorati](docs/fantasmi-colorati.gif) | ![Arcobaleno](docs/arcobaleno.gif) |

## Controlli rapidi

Fai clic sull’icona nella barra dei menu per vedere l’anteprima in tempo reale e i controlli rapidi. Con il tasto destro apri il menu classico. Le impostazioni sono disponibili in italiano e inglese.

- **Sfocatura di movimento** campiona il percorso del puntatore. L’esposizione determina la durata della scia, l’intensità ne regola l’opacità e il limite di lunghezza evita scie eccessive dopo un movimento rapido.
- **Cursori fantasma** può seguire la forma del cursore di sistema. Ogni campione conserva l’immagine e il punto attivo. Disattiva Follow cursor per usare sempre la freccia classica.
- **Preset** include Sfocatura di movimento, Windhawk Classic, Arcobaleno, Minimal, Neon e Presentazione. Con il pulsante + salvi una copia. Puoi importare ed esportare i preset grafici in JSON da Impostazioni → Clic. Le regole per app e le scorciatoie restano sul Mac.
- **Clic** permette di scegliere i due colori dei clic, l’impulso del doppio clic, l’evidenziazione del trascinamento e l’alone. Puoi anche localizzare il puntatore premendo due volte Control.
- **Regole** permette di sospendere gli effetti per una singola app, assegnarle un preset o sospendere gli effetti a schermo intero. Le nuove regole disattivano gli effetti per l’app scelta. Per assegnarle un preset usa il menu a discesa.
- **Effetti** include la frequenza dei fotogrammi adattiva e un limite di 30 FPS quando il Mac è alimentato a batteria.

## Installa

1. Scarica lo ZIP qui sopra, estrai i file e sposta CursorTrail in Applicazioni. Chiudi prima qualsiasi copia precedente.
2. Apri l’app. Se macOS la blocca, chiudi l’avviso. Se ti fidi del file scaricato, apri Impostazioni di Sistema → Privacy e sicurezza, scorri fino a Sicurezza e fai clic su **Apri comunque**. Autenticati e conferma con **Apri**. Questa versione ha una firma ad hoc e non è stata autenticata da Apple.
3. Fai clic sull’icona nella barra dei menu per scegliere un preset. Con il tasto destro accedi alle scorciatoie.

Gli utenti Homebrew possono installare con `brew install --cask mdrzn/tap/cursortrail`.

## Aggiornamenti automatici

Le versioni precedenti a 0.2.0 richiedono un aggiornamento manuale una tantum. Sparkle controlla GitHub ogni giorno e verifica il feed e le firme dell'archivio. Apri Impostazioni → Generale per modificare le preferenze o controllare ora.

CursorTrail può riavviarsi per installare un aggiornamento verificato dopo 30 secondi di inattività di mouse e tastiera, una volta chiusi il pannello e le impostazioni. Disattiva il riavvio automatico per installare gli aggiornamenti all’uscita, oppure disattiva il download automatico per esaminarli prima.

## Compilazione e pubblicazione

Installa gli strumenti da riga di comando di Xcode ed esegui `./build.sh` in una copia pulita del repository. La prima compilazione scarica la versione prevista dell’SDK Sparkle e ne verifica il checksum SHA-256. Esegui `bash tests/check.sh` per i test di rendering. Usa `./make-gifs.sh` (richiede ffmpeg) e `./make-screenshots.sh` per rigenerare le demo fuori schermo.

Per pubblicare, salva prima il nuovo `VERSION` in un commit. Esegui `./prepare-release.sh` con la chiave di firma originale salvata nel Portachiavi alla voce `local.cursortrail`. Allega `CursorTrail.zip` e `appcast.xml` da `dist/vX.Y.Z` alla stessa release stabile più recente su GitHub, con il tag `vX.Y.Z`. Conserva una copia sicura della chiave privata fuori dal repository.

## Limitazioni

- Il campionamento del cursore dinamico usa NSCursor.currentSystem di AppKit deprecato. I cambiamenti sono campionati fino a 30 volte al secondo mentre si muove. I cursori personalizzati e i puntatori nascosti possono essere riportati in modo errato, specialmente nei giochi. Usa le esclusioni per-app in quei casi.
- Le esclusioni del cursore usano forme standard AppKit. La regola a schermo intero si basa sulle opzioni di presentazione del sistema e può perdere app con gestione delle finestre personalizzata.
- La traccia è disegnata in un overlay appena sotto il cursore reale.

## Crediti

Realizzato da [mdrzn](https://github.com/mdrzn).

Ispirato alla mod [Cursor Trail](https://windhawk.net/mods/cursor-trail) per Windhawk di [Ulrizza](https://github.com/Ulrizza) (MIT). CursorTrail è una reimplementazione indipendente per macOS con i valori predefiniti della mod originale.

## Licenza

GPL-3.0-or-later, vedi [LICENSE](LICENSE).
