# Hilfsfunktionen, um Tasten und Ordner in Elgato-Stream-Deck-Profilen (ProfilesV3) anzulegen.
# Wird von install.ps1 per Dot-Sourcing geladen. Nur ASCII, damit Windows PowerShell 5.1 die Datei sicher liest.
#
# Testhilfen (optional, vor dem Laden setzen):
#   $global:SdtProfilesDir = anderer Profilordner (z. B. eine Kopie zum Testen)
#   $global:SdtNoRestart   = $true  -> Stream-Deck-App nicht beenden/starten
#   $global:SdtAntworten   = @{ Frage-Schluessel = 'Antwort' }  -> keine Rueckfragen

function Read-SdtAntwort([string]$Schluessel, [string]$Frage, [string]$Standard = '') {
  if ($global:SdtAntworten -and $global:SdtAntworten.ContainsKey($Schluessel)) { return [string]$global:SdtAntworten[$Schluessel] }
  $zusatz = if ($Standard) { " [$Standard]" } else { '' }
  $a = Read-Host "$Frage$zusatz"
  if ([string]::IsNullOrWhiteSpace($a)) { return $Standard }
  return $a.Trim()
}

function Get-SdProfilesDir {
  if ($global:SdtProfilesDir) { return $global:SdtProfilesDir }
  return (Join-Path $env:APPDATA 'Elgato\StreamDeck\ProfilesV3')
}

function Read-SdJson([string]$Pfad) { Get-Content $Pfad -Raw -Encoding UTF8 | ConvertFrom-Json }

function Save-SdJson($Objekt, [string]$Pfad) {
  $json = $Objekt | ConvertTo-Json -Depth 64 -Compress
  [IO.File]::WriteAllText($Pfad, $json, (New-Object Text.UTF8Encoding $false))
}

# Bekannte Stream-Deck-Modelle (Raster). Andere Geraete (z. B. Corsair-Tastaturen) werden ausgelassen.
function Get-SdKnownGrid([string]$Modell) {
  switch -Regex ($Modell) {
    '^20GAT' { return @{ Cols = 8; Rows = 4; Name = 'Stream Deck XL' } }
    '^20GA[AB]|^20GBA' { return @{ Cols = 5; Rows = 3; Name = 'Stream Deck (15 Tasten)' } }
    '^20GAI|^20GBH' { return @{ Cols = 3; Rows = 2; Name = 'Stream Deck Mini' } }
    '^20GBD' { return @{ Cols = 4; Rows = 2; Name = 'Stream Deck +' } }
    '^20GBJ' { return @{ Cols = 4; Rows = 2; Name = 'Stream Deck Neo' } }
    '^VSD|^20G' { return @{ Cols = 0; Rows = 0; Name = "Stream Deck ($Modell)" } }
  }
  return $null
}

function Get-SdGrid([string]$Modell) {
  $g = Get-SdKnownGrid $Modell
  if ($g -and $g.Cols -gt 0) { return $g }
  $c = [int](Read-SdtAntwort 'GridCols' "Wie viele Tasten-SPALTEN hat dein Geraet '$Modell'?" '5')
  $r = [int](Read-SdtAntwort 'GridRows' 'Wie viele Tasten-ZEILEN hat es?' '3')
  return @{ Cols = $c; Rows = $r; Name = $Modell }
}

# Fragt nach dem Profil, in das die Tasten sollen. Gibt Objekt mit Dir, Manifest, Grid zurueck.
function Select-SdProfile {
  $root = Get-SdProfilesDir
  if (-not (Test-Path $root)) { throw "Kein Stream-Deck-Profilordner gefunden ($root). Ist die Stream-Deck-App (Version 6 oder neuer) installiert?" }
  $liste = @()
  foreach ($d in Get-ChildItem $root -Directory -Filter '*.sdProfile') {
    $m = Read-SdJson (Join-Path $d.FullName 'manifest.json')
    if (-not $m.Device) { continue }
    $known = Get-SdKnownGrid $m.Device.Model
    if (-not $known) { continue }
    $liste += [pscustomobject]@{ Dir = $d.FullName; Manifest = $m; Name = $m.Name; Modell = $m.Device.Model; Geraet = $known.Name }
  }
  if ($liste.Count -eq 0) { throw 'Keine Stream-Deck-Profile gefunden.' }
  Write-Host ''
  Write-Host 'Gefundene Stream-Deck-Profile:'
  for ($i = 0; $i -lt $liste.Count; $i++) {
    Write-Host ("  {0}) {1}  ({2})" -f ($i + 1), $liste[$i].Name, $liste[$i].Geraet)
  }
  $wahl = if ($liste.Count -eq 1) { '1' } else { Read-SdtAntwort 'Profil' 'Nummer des Profils, in das die Tasten sollen' '1' }
  $p = $liste[[int]$wahl - 1]
  if (-not $p) { throw "Ungueltige Auswahl: $wahl" }
  $p | Add-Member Grid (Get-SdGrid $p.Modell)
  return $p
}

# Ordner der aktuell angezeigten (sonst ersten) Seite eines Profils
function Get-SdPageDir($Profil) {
  $pages = $Profil.Manifest.Pages
  $id = if ($pages.Current) { $pages.Current } elseif ($pages.Default) { $pages.Default } else { @($pages.Pages)[0] }
  $dir = Join-Path $Profil.Dir ('Profiles\' + $id.ToUpper())
  if (-not (Test-Path (Join-Path $dir 'manifest.json'))) {
    New-Item -ItemType Directory -Force $dir | Out-Null
    Save-SdJson ([pscustomobject]@{ Controllers = @([pscustomobject]@{ Actions = [pscustomobject]@{}; Type = 'Keypad' }); Icon = ''; Name = '' }) (Join-Path $dir 'manifest.json')
  }
  return $dir
}

function Get-SdActions($Manifest) {
  $k = @($Manifest.Controllers | Where-Object { $_.Type -eq 'Keypad' -or -not $_.Type })[0]
  if (-not $k) { throw 'Seite hat keinen Tasten-Bereich.' }
  if (-not $k.Actions) { $k | Add-Member -Force Actions ([pscustomobject]@{}) }
  return $k.Actions
}

# Erster freier Platz (Zeile fuer Zeile)
function Find-SdFreeSlot($Actions, $Grid, [string[]]$AuchBelegt = @()) {
  for ($r = 0; $r -lt $Grid.Rows; $r++) { for ($c = 0; $c -lt $Grid.Cols; $c++) {
    $k = "$c,$r"
    if (-not ($Actions.PSObject.Properties.Name -contains $k) -and -not ($AuchBelegt -contains $k)) { return $k }
  } }
  return $null
}

function New-SdState([string]$Bild, [string]$Titel) {
  [pscustomobject]@{ FontFamily = ''; FontSize = 12; FontStyle = ''; FontUnderline = $false; Image = $(if ($Bild) { 'Images/' + $Bild } else { '' })
    OutlineThickness = 2; ShowTitle = [bool](-not $Bild); Title = $Titel; TitleAlignment = 'bottom'; TitleColor = '#ffffff' }
}

function New-SdOpen([string]$Pfad, [string]$Bild, [string]$Titel) {
  [pscustomobject]@{ ActionID = [guid]::NewGuid().ToString(); LinkedTitle = $true; Name = 'Open'
    Plugin = [pscustomobject]@{ Name = 'Open'; UUID = 'com.elgato.streamdeck.system.open'; Version = '1.0' }
    Resources = $null; Settings = [pscustomobject]@{ path = '"' + $Pfad + '"' }; State = 0
    States = @(New-SdState $Bild $Titel); UUID = 'com.elgato.streamdeck.system.open' }
}

function New-SdDelay([int]$Ms) {
  [pscustomobject]@{ ActionID = [guid]::NewGuid().ToString(); LinkedTitle = $true; Name = 'Delay'
    Plugin = [pscustomobject]@{ Name = 'Multi Action'; UUID = 'com.elgato.streamdeck.multiactions'; Version = '1.0' }
    Resources = $null; Settings = [pscustomobject]@{ delay = $Ms }; State = 0; States = @([pscustomobject]@{}); UUID = 'com.elgato.streamdeck.multiactions.delay' }
}

function New-SdMulti([object[]]$Schritte, [string]$Bild, [string]$Titel) {
  [pscustomobject]@{ ActionID = [guid]::NewGuid().ToString()
    Actions = @([pscustomobject]@{ Actions = @($Schritte) }, [pscustomobject]@{ Actions = @() })
    LinkedTitle = $true; Name = 'Multi Action'
    Plugin = [pscustomobject]@{ Name = 'Multi Action'; UUID = 'com.elgato.streamdeck.multiactions'; Version = '1.0' }
    Resources = $null; Settings = [pscustomobject]@{}; State = 0; States = @(New-SdState $Bild $Titel); UUID = 'com.elgato.streamdeck.multiactions.routine' }
}

# OBS-Szenen-Taste (Elgato-OBS-Plugin). State 0 = Szene aktiv, State 1 = inaktiv.
function New-SdObsScene([string]$Szene, [string]$BildAktiv, [string]$BildInaktiv) {
  $ver = '3.0'
  $pm = Join-Path $env:APPDATA 'Elgato\StreamDeck\Plugins\com.elgato.obsstudio.sdPlugin\manifest.json'
  if (Test-Path $pm) { try { $ver = (Get-Content $pm -Raw | ConvertFrom-Json).Version } catch {} }
  [pscustomobject]@{ ActionID = [guid]::NewGuid().ToString(); LinkedTitle = $true; Name = 'Scene'
    Plugin = [pscustomobject]@{ Name = 'OBS Studio'; UUID = 'com.elgato.obsstudio'; Version = $ver }
    Resources = $null; Settings = [pscustomobject]@{ scene = $Szene; target = 'preview' }; State = 1
    States = @((New-SdState $BildAktiv $Szene), (New-SdState $BildInaktiv $Szene)); UUID = 'com.elgato.obsstudio.scene' }
}

function New-SdBack {
  [pscustomobject]@{ ActionID = [guid]::NewGuid().ToString(); LinkedTitle = $true; Name = 'Parent Folder'
    Plugin = [pscustomobject]@{ Name = 'Open Parent Folder'; UUID = 'com.elgato.streamdeck.profile.backtoparent'; Version = '1.0' }
    Resources = $null; Settings = [pscustomobject]@{}; State = 0; States = @([pscustomobject]@{}); UUID = 'com.elgato.streamdeck.profile.backtoparent' }
}

# Legt einen Ordner (Unterseite) an. $Tasten: geordnete Hashtable "Spalte,Zeile" -> Aktion. $Bilder: Liste von PNG-Pfaden.
# Gibt die Ordner-Taste zurueck, die man auf die Elternseite legt.
function New-SdFolder($Profil, $Tasten, [string[]]$Bilder, [string]$OrdnerBild, [string]$Titel) {
  $uuid = [guid]::NewGuid().ToString()
  $dir = Join-Path $Profil.Dir ('Profiles\' + $uuid.ToUpper())
  New-Item -ItemType Directory -Force (Join-Path $dir 'Images') | Out-Null
  foreach ($b in $Bilder) { Copy-Item $b (Join-Path $dir 'Images') -Force }
  $acts = [ordered]@{ '0,0' = (New-SdBack) }
  foreach ($k in $Tasten.Keys) { $acts[$k] = $Tasten[$k] }
  Save-SdJson ([pscustomobject]@{ Controllers = @([pscustomobject]@{ Actions = [pscustomobject]$acts; Type = 'Keypad' }); Icon = ''; Name = '' }) (Join-Path $dir 'manifest.json')
  [pscustomobject]@{ ActionID = [guid]::NewGuid().ToString(); LinkedTitle = $true; Name = 'Create Folder'
    Plugin = [pscustomobject]@{ Name = 'Create Folder'; UUID = 'com.elgato.streamdeck.profile.openchild'; Version = '1.0' }
    Resources = $null; Settings = [pscustomobject]@{ ProfileUUID = $uuid }; State = 0
    States = @(New-SdState $OrdnerBild $Titel); UUID = 'com.elgato.streamdeck.profile.openchild' }
}

# Legt eine Taste auf den ersten freien Platz einer Seite. Gibt den Platz zurueck.
function Add-SdKeyToPage([string]$PageDir, $Grid, $Aktion, [string[]]$Bilder) {
  $file = Join-Path $PageDir 'manifest.json'
  $m = Read-SdJson $file
  $acts = Get-SdActions $m
  $slot = Find-SdFreeSlot $acts $Grid
  if (-not $slot) { throw 'Auf der aktuellen Stream-Deck-Seite ist kein Platz mehr frei. Bitte eine Taste freimachen und den Installer nochmal starten.' }
  New-Item -ItemType Directory -Force (Join-Path $PageDir 'Images') | Out-Null
  foreach ($b in $Bilder) { Copy-Item $b (Join-Path $PageDir 'Images') -Force }
  $acts | Add-Member -NotePropertyName $slot -NotePropertyValue $Aktion
  Save-SdJson $m $file
  return $slot
}

function Stop-SdApp {
  if ($global:SdtNoRestart) { return }
  $p = Get-Process StreamDeck -ErrorAction SilentlyContinue
  if ($p) {
    Write-Host 'Beende die Stream-Deck-App (sonst ueberschreibt sie die Aenderung) ...'
    $p | Stop-Process -Force
    $p | Wait-Process -Timeout 20 -ErrorAction SilentlyContinue
    Start-Sleep 2
  }
}

function Start-SdApp {
  if ($global:SdtNoRestart) { return }
  $exe = Join-Path $env:ProgramFiles 'Elgato\StreamDeck\StreamDeck.exe'
  if (Test-Path $exe) { Start-Process $exe; Write-Host 'Stream-Deck-App wird wieder gestartet.' }
}

function Backup-SdProfiles {
  $quelle = Get-SdProfilesDir
  $ziel = Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('StreamDeck-Sicherung-' + (Get-Date -Format 'yyyy-MM-dd_HHmmss'))
  if ($global:SdtProfilesDir) { $ziel = $global:SdtProfilesDir + '-Sicherung-' + (Get-Date -Format 'HHmmss') }
  Copy-Item $quelle (Join-Path $ziel 'ProfilesV3') -Recurse
  Write-Host "Sicherung der Stream-Deck-Profile: $ziel"
  return $ziel
}

function New-SdtShortcut([string]$Pfad, [string]$Ziel, [string]$Argumente, [string]$Arbeitsordner) {
  $sh = New-Object -ComObject WScript.Shell
  $l = $sh.CreateShortcut($Pfad); $l.TargetPath = $Ziel; $l.Arguments = $Argumente
  if ($Arbeitsordner) { $l.WorkingDirectory = $Arbeitsordner }
  $l.Save()
}

# Liest die obs-websocket-Einstellungen und warnt, wenn der Server aus ist.
function Test-SdtObsWebsocket {
  $f = Join-Path $env:APPDATA 'obs-studio\plugin_config\obs-websocket\config.json'
  if (-not (Test-Path $f)) { Write-Warning 'OBS-WebSocket-Einstellungen nicht gefunden. In OBS: Werkzeuge > WebSocket-Servereinstellungen > "WebSocket-Server aktivieren" anhaken.'; return }
  $c = Get-Content $f -Raw | ConvertFrom-Json
  if (-not $c.server_enabled) { Write-Warning 'Der OBS-WebSocket-Server ist aus. In OBS: Werkzeuge > WebSocket-Servereinstellungen > "WebSocket-Server aktivieren" anhaken. Sonst funktionieren die Tasten nicht.' }
  else { Write-Host "OBS-WebSocket ist an (Port $($c.server_port))." }
}
