' Crash Compass: run a headless evidence collection with no visible window.
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
folder = fso.GetParentFolderName(WScript.ScriptFullName)
rc = shell.Run("powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " & Chr(34) & folder & "\AutoCollect.ps1" & Chr(34) & " -NoNotify", 0, True)
WScript.Quit rc

