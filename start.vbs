Option Explicit

Dim fs, shell, scriptDir, command
Set fs = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")
scriptDir = fs.GetParentFolderName(WScript.ScriptFullName)
command = "powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & fs.BuildPath(scriptDir, "tray.ps1") & Chr(34)
If WScript.Arguments.Count = 0 Then
    command = command & " -OpenWindow"
ElseIf LCase(WScript.Arguments(0)) <> "--tray-only" Then
    command = command & " -OpenWindow"
End If
shell.Run command, 0, False
