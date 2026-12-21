' Startet Fenster-uebernehmen.ps1 unsichtbar (kein Konsolenfenster, damit das Spiel vorne bleibt).
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\Fenster-uebernehmen.ps1""", 0, False
