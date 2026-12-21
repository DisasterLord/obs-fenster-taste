# OBS-Fenster-Taste für Stream Deck

Eine Stream-Deck-Taste, die deine OBS-**Fensteraufnahme** auf das Fenster umstellt, das gerade vorne ist. Du musst im Stream nicht mehr in den Eigenschaften der Quelle das richtige Spiel suchen.

**Benutzen:** Spiel starten, einmal hineinklicken, damit es vorne ist, und die Taste **FENSTER** drücken. Fertig.

- Die Taste nutzt die normale Fensteraufnahme, nicht die Spielaufnahme. Deshalb klappt sie auch bei Spielen, die bei der Spielaufnahme schwarz bleiben.
- OBS, Stream Deck, Konsolenfenster und den Desktop lässt sie aus. Ist eins davon vorne, nimmt sie das nächste Fenster dahinter.
- Sie merkt sich das Spiel über die Programmdatei. Wenn sich der Fenstertitel ändert, z. B. durch einen Ladebildschirm, bleibt das Bild trotzdem.

## Voraussetzungen

- Windows 10/11
- OBS Studio 28 oder neuer, mit eingeschaltetem WebSocket-Server: in OBS **Werkzeuge → WebSocket-Servereinstellungen → „WebSocket-Server aktivieren“**
- In deiner Szene eine Quelle vom Typ **Fensteraufnahme**. Den Namen fragt der Installer ab.
- Elgato Stream Deck mit der Stream-Deck-App 6 oder neuer

## Installieren

PowerShell öffnen (Startmenü → „PowerShell“) und diesen Befehl einfügen:

```powershell
irm https://raw.githubusercontent.com/DisasterLord/obs-fenster-taste/main/install.ps1 | iex
```

Der Installer:
1. lädt die Dateien nach `%USERPROFILE%\StreamDeck-Tools\obs-fenster-taste`,
2. fragt nach dem Namen deiner Fensteraufnahme-Quelle in OBS,
3. fragt, in welches Stream-Deck-Profil die Taste soll,
4. beendet die Stream-Deck-App und sichert alle Profile nach `Dokumente\StreamDeck-Sicherung-<Datum>`,
5. legt die Taste **FENSTER** auf der aktuellen Seite auf den ersten freien Platz,
6. startet die Stream-Deck-App wieder.

## Einstellungen

`%USERPROFILE%\StreamDeck-Tools\obs-fenster-taste\einstellungen.json`

```json
{ "Quelle": "Fensteraufnahme" }
```

## Wenn etwas nicht klappt

- Jeder Tastendruck wird mitgeschrieben in `tool\letzter-lauf.log`, mit dem Fenster, das genommen wurde, oder dem Fehler.
- „OBS antwortet nicht“ bedeutet: OBS läuft nicht, oder der WebSocket-Server ist aus.
- „No source was found“ bedeutet: Der Name in `einstellungen.json` stimmt nicht mit der Quelle in OBS überein.
- Von Hand testen, ohne etwas zu ändern:
  ```powershell
  & "$env:USERPROFILE\StreamDeck-Tools\obs-fenster-taste\tool\Fenster-uebernehmen.ps1" -Test
  ```

## Wie es funktioniert

Die Taste startet über `tool\Fenster-uebernehmen.vbs` unsichtbar das PowerShell-Skript `tool\Fenster-uebernehmen.ps1`. Unsichtbar, damit kein Fenster das Spiel verdeckt. Das Skript liest das Vordergrundfenster aus und trägt es per obs-websocket in die Quelle ein. Port und Passwort liest es bei jedem Start aus der OBS-Konfiguration.
