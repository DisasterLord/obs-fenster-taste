# Gemeinsame Funktionen fuer obs-websocket v5 (wird per Dot-Sourcing geladen).
# Port und Passwort werden zur Laufzeit aus der OBS-Konfiguration gelesen.

function Connect-Obs {
  $cfg = Get-Content (Join-Path $env:APPDATA 'obs-studio\plugin_config\obs-websocket\config.json') -Raw | ConvertFrom-Json
  $port = if ($cfg.server_port) { $cfg.server_port } else { 4455 }
  $script:ObsWs = New-Object System.Net.WebSockets.ClientWebSocket
  $script:ObsCt = [Threading.CancellationToken]::None
  if (-not $script:ObsWs.ConnectAsync([Uri]"ws://127.0.0.1:$port", $script:ObsCt).Wait(5000)) { throw 'OBS antwortet nicht (laeuft OBS?)' }
  $hello = Receive-ObsJson
  $identify = @{ rpcVersion = 1; eventSubscriptions = 0 }
  if ($hello.d.authentication) {
    $secret = Get-ObsSha ($cfg.server_password + $hello.d.authentication.salt)
    $identify.authentication = Get-ObsSha ($secret + $hello.d.authentication.challenge)
  }
  Send-ObsJson @{ op = 1; d = $identify }
  if ((Receive-ObsJson).op -ne 2) { throw 'Anmeldung bei OBS fehlgeschlagen' }
}

function Disconnect-Obs {
  if ($script:ObsWs -and $script:ObsWs.State -eq 'Open') { try { $script:ObsWs.CloseAsync('NormalClosure', 'fertig', $script:ObsCt).Wait(2000) | Out-Null } catch {} }
}

function Get-ObsSha($s) { [Convert]::ToBase64String([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($s))) }

function Send-ObsJson($o) {
  $b = [Text.Encoding]::UTF8.GetBytes(($o | ConvertTo-Json -Depth 10 -Compress))
  $script:ObsWs.SendAsync((New-Object ArraySegment[byte] -ArgumentList @(, $b)), 'Text', $true, $script:ObsCt).Wait()
}

function Receive-ObsJson {
  $buf = New-Object byte[] 65536; $ms = New-Object IO.MemoryStream
  do {
    $task = $script:ObsWs.ReceiveAsync((New-Object ArraySegment[byte] -ArgumentList @(, $buf)), $script:ObsCt)
    if (-not $task.Wait(5000)) { throw 'Zeitueberschreitung beim Warten auf OBS' }
    $ms.Write($buf, 0, $task.Result.Count)
  } while (-not $task.Result.EndOfMessage)
  [Text.Encoding]::UTF8.GetString($ms.ToArray()) | ConvertFrom-Json
}

# Fuehrt eine Anfrage aus und gibt responseData zurueck (wirft bei Fehler).
function Invoke-Obs([string]$Typ, $Daten = @{}) {
  $id = [guid]::NewGuid().ToString()
  Send-ObsJson @{ op = 6; d = @{ requestType = $Typ; requestId = $id; requestData = $Daten } }
  do { $r = Receive-ObsJson } while ($r.op -ne 7 -or $r.d.requestId -ne $id)
  if (-not $r.d.requestStatus.result) { throw "OBS ($Typ): $($r.d.requestStatus.comment)" }
  $r.d.responseData
}
