# Verifica della backup RAM MVS

In attract, il test richiede zero scritture e zero sblocchi. Ammette letture della directory e dei 336 byte della classifica nel blocco assegnato all'NGH 0538. Per una partita che registra un punteggio, `tests/ranking.lua` verifica il salvataggio dopo l'inserimento delle iniziali e il caricamento al successivo avvio. I due record da 168 byte contengono la classifica corrente e la precedente. Ciascuno comprende dieci posizioni da 16 byte, una somma di controllo e una firma scritta per ultima. La [prova multislot](multislot.md) descrive la protezione della work RAM BIOS e la rotazione a fine demo.

### Versione precedente

Cartuccia `aerofgtn`, NGH 0538, derivata da fz75 (`5ddca0f`). P1 da 1 MiB, CRC32 `e9c788af`, SHA1 `21f7cb52922d7665e16315fc38b18bbdab57c492`. Le altre cinque ROM sono identiche byte per byte a fz75. La compilazione predefinita produce gli stessi dati del set installato nel launcher.

## Disposizione della memoria

- All'ingresso, il programma blocca la backup RAM, conserva i 16 byte dei soft DIP nei registri e li copia nella work RAM dopo l'azzeramento.
- Le due tilemap arcade occupano 16 KiB nella VRAM LSPC. La P1 `c2702eb5` usa le righe 16–31 delle colonne 93–348. Le parole VRAM `$6000–$6A7F` contengono le colonne di fondale in preparazione. Due bitmap nella work RAM registrano il formato dei blocchi e permettono di azzerare logicamente una tilemap. Il trasferimento usa un buffer di 128 byte a `$10E28A–$10E309`. Le colonne 1–21 mostrano BG0, le colonne 22–71 ospitano i due gruppi per gli oggetti dietro il primo piano, sentinelle incluse, e le colonne 72–92 mostrano BG1.
- La tabella sprite da 32 KiB viene letta dalla P-ROM tramite 128 puntatori. Le sette pagine modificabili dal gioco occupano 1.792 byte nella work RAM a partire da `$10C900`.
- Palette, parole di scroll, attributi sprite e stato del port risiedono nella work RAM. La cartuccia mantiene il formato PROGBK1 + CHA256.

## Risultati della precedente P1 e9c788af in MAME 0.289

Il test fotografa i 65.536 byte alla presa di controllo della cartuccia e li confronta a fine prova. Osserva le letture e scritture del 68000 nell'intera finestra `$D00000–$DFFFFF`, compresi i mirror, e le scritture al registro di sblocco. Le operazioni del BIOS durante l'avvio precedono la prima fotografia.

| Configurazione | Fotogrammi video dopo la presa di controllo | Letture / scritture del gioco | Sblocchi | Byte cambiati |
|---|---:|---:|---:|---:|
| MV-1, BIOS europeo, partita automatica | 74.000 | 0 / 0 | 0 | 0 |
| MV-1, Universe BIOS 4.0 | 3.200 | 0 / 0 | 0 | 0 |
| MV-2F, Aero Fighters nello slot 1, Goal! Goal! Goal! nello slot 2 | 3.200 | 0 / 0 | 0 | 0 |
| MV-2F, stesse cartucce in ordine inverso | 3.200 | 0 / 0 | 0 | 0 |
| MV-2F, Aero Fighters nello slot 2, NVRAM preesistente con firma | 5.200 | 0 / 0 | 0 | 0 |

Nell'ultima prova, 256 byte `A5` inseriti nel file NVRAM di prova a offset `$F000` erano presenti sia alla presa di controllo sia a fine partita. In tutte le prove la cartuccia ha preso il controllo una sola volta e gli indirizzi logici delle tilemap non hanno generato accessi diretti al bus.

Su MV-1 il log del gioco ha registrato gli indici di livello da 1 a 8 e attività dei boss in ciascuno. Un secondo replay avviato dal launcher ha raggiunto 1.700 aggiornamenti del gioco con credito, selezione pilota, primo livello e uscita audio stereo attiva. Queste prove riguardano il software emulato. La verifica su MVS fisico e la rotazione automatica del BIOS multislot restano distinte.

Come controllo positivo, la versione fz75 sullo stesso modello MV-2F ha generato uno sblocco e 5.628.567 scritture in 2.600 fotogrammi. Ha toccato 64.480 byte distinti e lasciato 37.915 byte diversi a fine prova.

## Ripetere il controllo rapido

Dalla cartella Windows che contiene il launcher e la cartella `AeroFgtNeo`, con il set installato:

```powershell
$env:BRAM_FRAMES = '3200'
& '.\run mvs.bat' -video none -sound none -nothrottle -cfg_directory 'AeroFgtNeo/out/test-bram/cfg' -nvram_directory 'AeroFgtNeo/out/test-bram/nvram' -seconds_to_run 140 -autoboot_script 'AeroFgtNeo/tests/backup_ram.lua'
```

Il risultato atteso è `BRAM PASS`. L'assenza del messaggio indica una prova incompleta. Per riprodurre le prove con input, impostare `BRAM_HARNESS` sul percorso di `tests/harness.lua`, `HARNESS_TARGET=neo` e `HARNESS_FRAMES` sopra la durata della prova. Il test lungo usa `HARNESS_BOTFILE=work/play/fp/botsel.lua`, `CONT=1` e `HARNESS_MOVIE` con il replay del launcher. Il bot accetta un percorso `OUT` con separatori `/` per scrivere il proprio `bot.txt`.
