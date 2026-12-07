# Mirage Raceway (RaceLobby) – WoW Forever

Wettrennen-Addon: Der Host erstellt eine Lobby, würfelt einen Zielort aus, alle bekommen einen Countdown von 10 Sekunden, wer zuerst ankommt, gewinnt. Optional mit Goldeinsätzen und Kassenbuch.

## Installation

Den Ordner `RaceLobby` nach `<WoW Forever>\Interface\AddOns\` kopieren und das Spiel neu starten.
Ohne Gruppe läuft alles als Solo-Test (Nachrichten werden lokal zugestellt).

## Befehle

| Befehl | Wirkung |
|---|---|
| `/mirage` (kurz `/mr`, oder `/raceway`) | Fenster öffnen/schließen. Der alte Befehl `/race` funktioniert weiter. |
| `/mirage create` / `join` / `leave` / `ready` | Lobby |
| `/mirage invite Name` | Spieler in die Gruppe einladen |
| `/mirage roll [1-3]` / `range 1-3` | Ziel würfeln (Stufe Easy/Medium/Hard), Reichweite Near/Medium/Far (Host) |
| `/mirage start` / `abort` / `next` | Rennen starten, abbrechen, neue Runde (Host) |
| `/mirage bet Gold` / `stake Gold` | Einsatz setzen / fester Einsatz für alle (Host, 0 = frei) |
| `/mirage ledger` / `board` / `minimap` | Kassenbuch, Abstandsliste, Minimap-Button ein/aus |
| `/mirage mark [1-3] [Name]` | aktuelle Position als eigenes Ziel speichern |
| `/mirage unmark Name` / `list` / `export` | eigene Ziele verwalten und exportieren |

## Regeln im Rennen

- Startpunkt = Position des Hosts beim Start; Teilnehmer müssen höchstens 50 Yards entfernt stehen.
- Bewegung während des Countdowns = Fehlstart (DQ).
- Ruhestein, Astraler Rückruf und Magier-Teleports = DQ. Reittier, Flugpunkte und Richtungspfeil sind einstellbar; das Ziel kann bis zum Start geheim bleiben.
- Als Geist zählt das Ziel nicht. Zeitlimit: 15 Minuten.
- Platzierung = Reihenfolge, in der die Ziel-Meldungen beim Host ankommen.

## Einsätze und Kassenbuch

- Jeder Teilnehmer setzt in der Lobby einen Einsatz in Gold (höchstens so viel, wie der Charakter besitzt).
- Fester Einsatz: Der Host trägt einen Betrag ein und schaltet „Fixed for all“ ein; alle anderen klicken „Accept“.
- Ohne festen Einsatz müssen alle genau den höchsten Einsatz setzen („Call“), sonst kann der Host nicht starten.
- Gewinner des Pots ist der bestplatzierte Spieler **mit** Einsatz; jeder andere Spieler mit Einsatz schuldet ihm seinen Einsatz.
- Das Addon bewegt kein Gold. Die Schulden stehen im Kassenbuch; nach dem Bezahlen per Handel oder Post auf „Settled“ klicken. Ist die andere Seite in der Gruppe, wird der Eintrag dort ebenfalls abgehakt.

## Zielorte

- `DestinationData.lua` enthält 528 Ziele auf beiden Kontinenten in drei Stufen: **Easy** (Hauptstädte, große Dörfer), **Medium** (Dörfer, Außenposten, Instanzeingänge), **Hard** (Felder, Höfe, Minen, kleine Orte).
- Die Koordinaten wurden gegen die Erkundungsdaten des Spiels geprüft bzw. über die Kartendaten von wowhead.com/forever nachgemessen. Ein Ziel gilt zusätzlich als erreicht, sobald man die gleichnamige Subzone/Zone betritt.
- Ortsnamen erscheinen in der Sprache des Spiel-Clients (über die Area-IDs in `ns.DEST_AREA`).
- Mit `/mirage mark` gespeicherte Ziele haben Vorrang vor der Datenbank.

## Design

- Look einer Goblin-Rennstrecke in Tausend Nadeln: dunkle Fenster, Kopfbanner, Zielflaggen-Streifen, Akzentfarben Wüstenorange, Gold und Goblin-Grün.
- Schrift **Russo One** (SIL Open Font License, Lizenz in `Media/RussoOne-OFL.txt`).
- Countdown als Startampel; HUD mit Kompass, Entfernung, Zeit, Live-Position und Fortschrittsbalken.
- Bausteine (Fenster, Knöpfe, Schalter, Eingabefelder) stehen in `Theme.lua`, die Texturen in `Media/`. Neu erzeugen mit `python tools/make_textures.py` und `python tools/make_logo.py` (Pillow).
- Neue Dateien erkennt WoW erst nach einem kompletten Neustart des Spiels, nicht nach `/reload`.
