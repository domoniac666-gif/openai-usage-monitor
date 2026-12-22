param([Parameter(Mandatory=$true)][string]$CodexExe,[Parameter(Mandatory=$true)][string]$PythonExe)
$ErrorActionPreference='Stop'
$CodexExe=(Resolve-Path -LiteralPath $CodexExe).Path
$PythonExe=(Resolve-Path -LiteralPath $PythonExe).Path
if ([IO.Path]::GetFileName($CodexExe) -ne 'codex.exe' -or [IO.Path]::GetFileName($PythonExe) -ne 'python.exe') { throw 'Trusted native executables required.' }
foreach ($Exe in @($CodexExe,$PythonExe)) {
 if ((Get-AuthenticodeSignature -LiteralPath $Exe).Status -ne 'Valid') { throw 'Valid executable signature required; verify publisher separately.' }
}
$Root=$PSScriptRoot
if ($Root.StartsWith('\\') -or $CodexExe.StartsWith('\\') -or $PythonExe.StartsWith('\\')) { throw 'Local paths required.' }
$PS=Join-Path $PSHOME 'powershell.exe'
$Created=$false
$Mutex=[Threading.Mutex]::new($true,'Local\CommunityUsageLauncher',[ref]$Created)
if (-not $Created) { $Mutex.Dispose(); throw 'Already running' }
$Children=@()
try {
 foreach ($Name in 'STOP_NATIF','STOP_IDENTITE','CACHE_V150.json','IDENTITE_V151.json') { Remove-Item -LiteralPath (Join-Path $Root $Name) -ErrorAction SilentlyContinue }
 $Children+=Start-Process -FilePath $PythonExe -ArgumentList @('-u',('"'+(Join-Path $Root 'Collector.py')+'"'),('"'+$Root+'"'),('"'+$CodexExe+'"')) -PassThru
 $Children+=Start-Process -FilePath $PS -ArgumentList @('-NoProfile','-STA','-File',('"'+(Join-Path $Root 'Identity.ps1')+'"')) -PassThru
 $Deadline=(Get-Date).AddSeconds(60)
 $Rows=@()
 do {
  Start-Sleep -Seconds 2
  try { $Rows=@((Get-Content -LiteralPath (Join-Path $Root 'IDENTITE_V151.json') -Raw | ConvertFrom-Json).Windows | Where-Object Verified) } catch {}
 } until ($Rows.Count -gt 0 -or (Get-Date) -gt $Deadline)
 if (-not $Rows.Count) { throw 'No verified ChatGPT window found.' }
 $Index=0
 foreach ($Row in $Rows) {
  $Index++
  $H=[long]$Row.HWND
  $Children+=Start-Process -FilePath $PS -ArgumentList @('-NoProfile','-STA','-File',('"'+(Join-Path $Root 'Panel.ps1')+'"'),'-Conversation',('Window_'+$H),'-ChatHandle',$H,'-PanelIndex',$Index) -PassThru
 }
 Read-Host 'Press Enter to stop this session / Entree pour arreter' | Out-Null
} finally {
 foreach ($Name in 'STOP_NATIF','STOP_IDENTITE') { New-Item -ItemType File -Path (Join-Path $Root $Name) -Force | Out-Null }
 foreach ($Child in $Children) { if (-not $Child.HasExited) { [void]$Child.CloseMainWindow() } }
 foreach ($Child in $Children) { if (-not $Child.HasExited -and -not $Child.WaitForExit(45000)) { Write-Warning "Process still running: $($Child.Id)" } }
 if (@($Children | Where-Object { -not $_.HasExited }).Count -eq 0) {
  foreach ($Name in 'CACHE_V150.json','IDENTITE_V151.json','IDENTITE_V151.json.bak','QUALIFICATION.json','CACHE_V150.json.tmp','IDENTITE_V151.json.tmp','QUALIFICATION.json.tmp','STOP_NATIF','STOP_IDENTITE') { Remove-Item -LiteralPath (Join-Path $Root $Name) -ErrorAction SilentlyContinue }
 }
 $Mutex.ReleaseMutex(); $Mutex.Dispose()
}
