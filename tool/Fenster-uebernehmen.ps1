# Uebernimmt das Fenster im Vordergrund in eine OBS-Fensteraufnahme (per obs-websocket v5).
# Aufruf: Fenster-uebernehmen.ps1 [-Quelle <Name>] [-Test] [-Fenster "Titel:Klasse:programm.exe"]
#   -Test:    zeigt nur an, welches Fenster genommen wuerde, und liest die Quelle aus OBS (aendert nichts).
#   -Fenster: setzt einen fertigen OBS-Fensterstring statt des Vordergrundfensters.
# Standardwert fuer -Quelle steht in einstellungen.json (eine Ebene ueber diesem Skript).
param(
  [string]$Quelle,
  [switch]$Test,
  [string]$Fenster
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ObsWs.ps1')
$logFile = Join-Path $PSScriptRoot 'letzter-lauf.log'
function Write-Log($t) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $t" | Out-File $logFile -Append -Encoding utf8; if ($Test) { Write-Output $t } }

$cfgFile = Join-Path (Split-Path $PSScriptRoot) 'einstellungen.json'
$cfg = if (Test-Path $cfgFile) { Get-Content $cfgFile -Raw | ConvertFrom-Json } else { $null }
if (-not $Quelle) { $Quelle = if ($cfg.Quelle) { $cfg.Quelle } else { 'Fensteraufnahme' } }

Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class FgWin {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
}
'@

# Fenster, die nie genommen werden sollen (Stream-Tools, Konsole, Desktop)
$ignorieren = @('obs64','StreamDeck','explorer','powershell','pwsh','conhost','WindowsTerminal','OpenConsole','wscript','cscript','ShellExperienceHost','SearchHost','StartMenuExperienceHost','TextInputHost')

function Get-WinInfo([IntPtr]$h) {
  $t = New-Object System.Text.StringBuilder 512; [void][FgWin]::GetWindowText($h, $t, 512)
  $c = New-Object System.Text.StringBuilder 256; [void][FgWin]::GetClassName($h, $c, 256)
  $procId = [uint32]0; [void][FgWin]::GetWindowThreadProcessId($h, [ref]$procId)
  $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
  [pscustomobject]@{ Handle = $h; Title = $t.ToString(); Class = $c.ToString(); Exe = if ($p) { $p.ProcessName + '.exe' } else { '' }; Name = if ($p) { $p.ProcessName } else { '' } }
}
function Test-Brauchbar($w) {
  $w.Title -and $w.Exe -and ($ignorieren -notcontains $w.Name) -and [FgWin]::IsWindowVisible($w.Handle) -and -not [FgWin]::IsIconic($w.Handle) -and ([FgWin]::GetAncestor($w.Handle, 2) -eq $w.Handle)
}
# OBS-Format: Titel:Klasse:Exe, dabei '#' -> '#22' und ':' -> '#3A'
function ConvertTo-ObsPart($s) { $s.Replace('#', '#22').Replace(':', '#3A') }

if ($Fenster) {
  $titel = ($Fenster -split ':')[0]; $fensterString = $Fenster
} else {
  # Vordergrundfenster; falls das ein ignoriertes Fenster ist, in der Z-Reihenfolge weitersuchen
  $h = [FgWin]::GetForegroundWindow(); $ziel = $null; $n = 0
  while ($h -ne [IntPtr]::Zero -and $n -lt 400) {
    $w = Get-WinInfo $h
    if (Test-Brauchbar $w) { $ziel = $w; break }
    $h = [FgWin]::GetWindow($h, 2); $n++   # GW_HWNDNEXT
  }
  if (-not $ziel) { Write-Log 'Kein passendes Fenster gefunden.'; exit 1 }
  $titel = $ziel.Title
  $fensterString = '{0}:{1}:{2}' -f (ConvertTo-ObsPart $ziel.Title), (ConvertTo-ObsPart $ziel.Class), (ConvertTo-ObsPart $ziel.Exe)
}
Write-Log "Fenster: $titel -> $fensterString"

try {
  Connect-Obs
  if ($Test) {
    $s = Invoke-Obs 'GetInputSettings' @{ inputName = $Quelle }
    Write-Log "TEST ok. Quelle '$Quelle' zeigt aktuell: $($s.inputSettings.window)"
  } else {
    # priority 2 = gleiche Programmdatei (bleibt, auch wenn sich der Fenstertitel aendert)
    Invoke-Obs 'SetInputSettings' @{ inputName = $Quelle; overlay = $true; inputSettings = @{ window = $fensterString; priority = 2 } } | Out-Null
    Write-Log "OK: '$Quelle' nimmt jetzt '$titel' auf."
  }
} catch {
  Write-Log "FEHLER: $($_.Exception.Message)"
  exit 2
} finally { Disconnect-Obs }
