# Aero Fighters MVS — work RAM BIOS e rotazione automatica

Le misure storiche che seguono riguardano il set `aerofgtn`, NGH `0538`, per PROGBK1 + CHA256. La P1 da 1 MiB ha CRC32 `283b61ae` e SHA1 `dc329babb5fc0d511bcd2425b0e9ecd353cd8b36`. La M1 da 128 KiB ha CRC32 `a97e623a` e SHA1 `2a5adc179ced70c61ae7273b199d9a1fc3e9b170`. S1, V1, C1 e C2 conservano i dati della versione precedente.

## Intervento

La P1 limita l'azzeramento iniziale e il test RAM arcade a indirizzi inferiori a `$10F300`. Anche gli otto stack del 68000, il trampolino del ciclo d'attesa e i dati temporanei del renderer stanno nella work RAM utente. Lo stack inattivo ha il primo indirizzo libero a `$10F300` e cresce verso il basso. I due percorsi di game over a `$196D4` e `$196E8` ricaricano il puntatore iniziale dello stack del rispettivo giocatore. Nel codice arcade ogni passaggio rimuoveva una longword in più.

Il punto `$1552` è il ramo di fine naturale della demo arcade. Il ramo usato quando il giocatore interrompe la demo con un credito o con Start segue un altro percorso. Alla fine naturale, sotto richiesta demo MVS e con saldo arcade vuoto, la P1 consulta in sola lettura il limite e gli NGH della directory slot del BIOS. Con almeno due cartucce presenti ferma il timer, riconsegna i vettori e lo stack al BIOS e salta a `SYSTEM_RETURN` (`$C00444`). È il BIOS a scegliere il prossimo gioco.

La M1 prepara il cambio ROM silenziando i canali YM2610 e copiando in RAM Z80 il codice di conferma. Nella traccia con Garou il comando di cambio ha ricevuto la risposta `01` con PC Z80 a `$FFFB`; quando il BIOS ha selezionato l'altra cartuccia, il PC Z80 era nel ciclo a `$FFFD`. Nel WAV stereo del launcher c'è uscita audio durante entrambe le demo e al rientro di Aero Fighters.

## Verifiche in MAME 0.289

`tests/multislot.lua` confronta tutta la work RAM riservata (`$10F300–$10FFFF`, 3.328 byte) e l'intera backup RAM prima e dopo ogni periodo di controllo della cartuccia. Sorveglia le scritture anche negli specchi della work RAM, il registro di sblocco della backup RAM e i margini degli stack durante il gioco. Un passaggio al prossimo gioco richiede l'esecuzione di codice di un altro NGH per almeno 60 fotogrammi campionati. Il conteggio delle entrate successive verifica anche il ritorno ad Aero Fighters.

| Configurazione | Fotogrammi video | Risultato |
|---|---:|---|
| MV-2F europeo, Aero Fighters e Goal! Goal! Goal!, entrambi gli ordini | 24.000 per ordine | Tre demo di Aero Fighters concluse con passaggio a Goal! in ciascun ordine |
| MV-2F, UniBIOS 4.0, Aero Fighters e Goal! | 24.000 | Tre passaggi a Goal! |
| MV-4F europeo, Aero Fighters nello slot 1 e Goal! nello slot 4 | 24.000 | Tre passaggi a Goal! con gli slot centrali vuoti |
| MV-2F europeo, launcher con Garou | 24.500 | Tre passaggi a Garou, con due rientri in Aero Fighters |
| MV-1 e MV-2F con una sola cartuccia | 9.500 e 9.000 | Un solo ingresso in Aero Fighters, zero ritorni al BIOS |
| MV-2F, credito inserito a ridosso della fine della demo | 12.400 | Aero Fighters mantiene lo slot |
| MV-2F, partita da un credito e successivo attract | 25.500 | Prima uscita dopo la partita e la successiva demo, poi normale rotazione |
| MV-2F, due giocatori con continue e bombe | 90.000 | 85.076 aggiornamenti del gioco in un solo ingresso, zero cambi di slot e zero scritture nei margini degli stack |

In tutte le configurazioni della tabella il monitor ha rilevato zero scritture nella work RAM BIOS e zero differenze tra le immagini di memoria rilevate durante il controllo di Aero Fighters.

La prova con NVRAM preesistente ha ritrovato intatta la firma di 256 byte a `$D0F000`. Durante la demo in quella prova ci sono state tre letture della directory, zero letture altrove in backup RAM, zero scritture e zero sblocchi. Dopo `SYSTEM_RETURN` il BIOS riprende la normale contabilità del cabinato. Le verifiche descritte sono in emulazione. La prova su scheda MVS fisica resta aperta.

## Riproduzione

Dalla cartella che contiene `candidate`, `mame` e il repository, `run mvs multislot.bat` avvia una MV-2F con Aero Fighters e la ROM locale di Garou. Per vedere la rotazione lasciare concludere la demo senza inserire crediti. Il launcher usa l'orientamento verticale di Aero Fighters. Per il test automatico con directory di configurazione e NVRAM isolate:

```powershell
$env:SLOT_EXPECT = 'rotate'
$env:SLOT_FRAMES = '24500'
& '.\run mvs multislot.bat' -video none -sound none -nothrottle -cfg_directory 'AeroFgtNeo/out/test-slot/cfg' -nvram_directory 'AeroFgtNeo/out/test-slot/nvram' -seconds_to_run 425 -autoboot_script 'AeroFgtNeo/tests/multislot.lua'
```

Il risultato atteso è `SLOT PASS`. Con il launcher a cartuccia singola usare `SLOT_EXPECT=stay`.
