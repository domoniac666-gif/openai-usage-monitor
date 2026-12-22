$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$Created = $false
$Mutex = [Threading.Mutex]::new($true,'Local\CommunityUsageIdentity',[ref]$Created)
if (-not $Created) { $Mutex.Dispose(); exit }
$File = Join-Path $PSScriptRoot 'IDENTITE_V151.json'
$Stop = Join-Path $PSScriptRoot 'STOP_IDENTITE'
try {
while (-not (Test-Path -LiteralPath $Stop)) {
    $Rows = @()
    try {
        $Ids = @(Get-Process ChatGPT -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Id)
        $AE = [System.Windows.Automation.AutomationElement]
        $Scope = [System.Windows.Automation.TreeScope]
        $Cond = [System.Windows.Automation.Condition]
        foreach ($W in $AE::RootElement.FindAll($Scope::Children,$Cond::TrueCondition)) {
            if ($W.Current.ProcessId -notin $Ids -or $W.Current.NativeWindowHandle -eq 0) { continue }
            $Docs = @(); $Titles = @(); $Modes = @()
            foreach ($E in $W.FindAll($Scope::Descendants,$Cond::TrueCondition)) {
                try {
                    $C = $E.Current
                    if (-not $C.Name) { continue }
                    $Type = $C.ControlType.ProgrammaticName
                    if ($Type -eq 'ControlType.Document' -and $C.AutomationId -eq 'RootWebArea') { $Docs += $C.Name }
                    if ($Type -eq 'ControlType.Button' -and $C.ClassName -match 'conversation-header-control' -and -not $C.IsOffscreen) { $Titles += $C.Name }
                    if ($Type -eq 'ControlType.Text' -and -not $C.IsOffscreen -and $C.Name -match '^(Instantané|Instant|Minimal|Moyen|Medium|Élevé|High|Très élevé|Extra High|Max|Ultra)$') { $Modes += $C.Name }
                } catch {}
            }
            $Common = @($Docs | Where-Object { $_ -in $Titles } | Sort-Object -Unique)
            $Rows += [pscustomobject]@{ HWND=$W.Current.NativeWindowHandle; Verified=($Common.Count -eq 1); Title=$(if ($Common.Count -eq 1) {$Common[0]} else {''}); Modes=@($Modes | Sort-Object -Unique) }
        }
    } catch { $Rows = @() }
    $Temp = "$File.tmp"
    @{Date=[datetimeoffset]::Now.ToString('o'); Windows=$Rows} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Temp -Encoding UTF8
    if (Test-Path -LiteralPath $File) { [IO.File]::Replace($Temp,$File,"$File.bak") } else { [IO.File]::Move($Temp,$File) }
    for ($i=0;$i -lt 30 -and -not (Test-Path -LiteralPath $Stop);$i++) { Start-Sleep -Seconds 1 }
}
} finally { $Mutex.ReleaseMutex(); $Mutex.Dispose() }
