# Installer: OBS-Fenster-Taste fuer Stream Deck
# Start (PowerShell):  irm https://raw.githubusercontent.com/DisasterLord/obs-fenster-taste/main/install.ps1 | iex
function Install-ObsFensterTaste {
  $ErrorActionPreference = 'Stop'
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
  $repo = 'DisasterLord/obs-fenster-taste'
  $ziel = if ($global:SdtZiel) { $global:SdtZiel } else { Join-Path $env:USERPROFILE 'StreamDeck-Tools\obs-fenster-taste' }

  Write-Host '=== OBS-Fenster-Taste fuer Stream Deck ===' -ForegroundColor Cyan
  if ($global:SdtQuelle) { New-Item -ItemType Directory -Force $ziel | Out-Null; Copy-Item (Join-Path $global:SdtQuelle '*') $ziel -Recurse -Force }
  else { Write-Host "Lade Dateien nach $ziel ..."; Install-SdtRepoBootstrap $repo $ziel }
  . (Join-Path $ziel 'lib\StreamDeckHelper.ps1')

  Test-SdtObsWebsocket
  Write-Host 'Du brauchst in OBS eine Quelle vom Typ "Fensteraufnahme". Die Taste stellt sie auf das Fenster um, das gerade vorne ist.'
  $quelle = Read-SdtAntwort 'Quelle' 'Wie heisst diese Fensteraufnahme-Quelle in OBS (genau wie in der Quellenliste)?' 'Fensteraufnahme'
  [IO.File]::WriteAllText((Join-Path $ziel 'einstellungen.json'), (@{ Quelle = $quelle } | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))

  $profil = Select-SdProfile
  $icon = Join-Path $ziel 'icons\fenster-uebernehmen.png'
  $taste = New-SdOpen (Join-Path $ziel 'tool\Fenster-uebernehmen.vbs') 'fenster-uebernehmen.png' 'Fenster'

  Stop-SdApp
  try {
    Backup-SdProfiles | Out-Null
    $slot = Add-SdKeyToPage (Get-SdPageDir $profil) $profil.Grid $taste @($icon)
  } finally { Start-SdApp }

  $sp, $ze = $slot -split ','
  Write-Host ''
  Write-Host "Fertig! Neue Taste 'FENSTER' im Profil '$($profil.Name)', Spalte $([int]$sp + 1), Zeile $([int]$ze + 1)." -ForegroundColor Green
  Write-Host 'Benutzen: ins Spiel klicken, damit es vorne ist, dann die Taste druecken.'
  Write-Host "Aendern: $ziel\einstellungen.json   Protokoll: $ziel\tool\letzter-lauf.log"
}

function Install-SdtRepoBootstrap([string]$Repo, [string]$Ziel) {
  $tmp = Join-Path $env:TEMP ('sdt-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory $tmp | Out-Null
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Invoke-WebRequest "https://github.com/$Repo/archive/refs/heads/main.zip" -OutFile (Join-Path $tmp 'repo.zip') -UseBasicParsing
  Expand-Archive (Join-Path $tmp 'repo.zip') $tmp
  $src = Get-ChildItem $tmp -Directory | Select-Object -First 1
  New-Item -ItemType Directory -Force $Ziel | Out-Null
  Copy-Item (Join-Path $src.FullName '*') $Ziel -Recurse -Force
  Remove-Item $tmp -Recurse -Force
}

try { Install-ObsFensterTaste } catch { Write-Host "FEHLER: $($_.Exception.Message)" -ForegroundColor Red }
