param(
    [ValidatePattern('^[A-Za-z0-9_-]{1,40}$')]
    [string]$Conversation = 'GENERAL',
    [string]$QuotaCache = '',
    [long]$ChatHandle = 0,
    [string]$IdentityCache = "",
    [ValidateRange(1,1000)][int]$PanelIndex = 1
)
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

$Created = $false
$Mutex = [System.Threading.Mutex]::new(
    $true, ('Local\CommunityUsagePanel_' + $Conversation), [ref]$Created
)

if (-not $Created) {
    $Mutex.Dispose()
    exit
}



[xml]$Xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="OpenAI Usage Community 1.0 RC3 - $Conversation"
        Width="280" SizeToContent="Height"
        ResizeMode="NoResize"
        WindowStyle="ToolWindow"
        Background="#202124"
        Foreground="#EEEEEE"
        Topmost="True"
        ShowInTaskbar="False">
    <Border Padding="10">
        <StackPanel>
            <TextBlock Text="OPENAI - UTILISATION Community 1.0 RC3"
                       FontSize="13" FontWeight="Bold"/>
            <Border Name="CodexStatus" Background="#666666"
        CornerRadius="4" Padding="6" Margin="0,8,0,5">
    <TextBlock Name="CodexText" Text="CODEX INTERDIT"
               HorizontalAlignment="Center"
               FontWeight="Bold" Foreground="White"/>
</Border>
<TextBlock Name="ConversationName" TextWrapping="Wrap" FontWeight="Bold" Margin="0,5,0,5"/>
<TextBlock Text="INSTANT - CONSIGNE LOCALE"
           FontSize="11" Foreground="#90CAF9"/>
<TextBlock Text="Projet communautaire indépendant"
           TextWrapping="Wrap" FontSize="10"/>
<CheckBox Name="CodexChoice" Content="Autoriser Codex (consigne locale)" Foreground="White" Margin="0,4,0,4" IsEnabled="False"/>
<TextBlock Name="ModeAlert" TextWrapping="Wrap" FontSize="11" FontWeight="Bold"/>
<TextBlock Name="ModeObserved" Text="Mode affiche : non verifie" TextWrapping="Wrap" FontSize="10" Visibility="Collapsed"/>
<TextBlock Text="Mode distant non vérifiable"
           FontSize="9" Foreground="#AAAAAA"/>
<CheckBox Name="PositionLock" Content="Verrouiller la position"
          Foreground="White" Margin="0,8,0,5"/>
<TextBlock Name="Plan" Foreground="#AAAAAA"
                       Margin="0,3,0,10"/>
            <TextBlock Name="Quota5H" Text="5 heures : --"/>
            <ProgressBar Name="Bar5H" Height="8"
                         Maximum="100" Margin="0,5,0,3"
                         Background="#414141"/>
            <TextBlock Name="Reset5H" FontSize="10"
                       Foreground="#AAAAAA"/>
            <TextBlock Name="QuotaWeek" Text="Semaine : --"
                       Margin="0,10,0,0"/>
            <ProgressBar Name="BarWeek" Height="8"
                         Maximum="100" Margin="0,5,0,3"
                         Background="#414141"/>
            <TextBlock Name="ResetWeek" FontSize="10"
                       Foreground="#AAAAAA"/>
            <TextBlock Name="Credits" Text="Credits : --"
                       Margin="0,10,0,0"/>
            <TextBlock Name="Updated" FontSize="10"
                       Foreground="#AAAAAA"
                       TextWrapping="Wrap" Margin="0,5,0,0"/>
        </StackPanel>
    </Border>
</Window>
"@

$Reader = [System.Xml.XmlNodeReader]::new($Xaml)
$Window = [Windows.Markup.XamlReader]::Load($Reader)

$Window.FindName("ConversationName").Text = $Conversation
$UI = @{}

foreach ($Name in @(
    'Plan','Quota5H','Bar5H','Reset5H',
    'QuotaWeek','BarWeek','ResetWeek',
    'Credits','Updated'
)) {
    $UI[$Name] = $Window.FindName($Name)
}

function Get-LatestQuota {

    $script:CacheState = $null
    $Cache = $QuotaCache
    if (-not $Cache) { $Cache = Join-Path $PSScriptRoot 'CACHE_V150.json' }

    if (-not (Test-Path -LiteralPath $Cache)) {
        return
    }

    $Stream = $null
    $Reader = $null

    try {
        $Share = [System.IO.FileShare]::ReadWrite -bor
                 [System.IO.FileShare]::Delete

        $Stream = [System.IO.File]::Open(
            $Cache,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            $Share
        )

        if ($Stream.Length -gt 1048576) {
            throw 'Cache trop volumineux'
        }

        $Reader = [System.IO.StreamReader]::new($Stream)
        $script:CacheState = $Reader.ReadToEnd() |
            ConvertFrom-Json

        if ($script:CacheState.Error) {
            return
        }

        $Age = (
            [datetimeoffset]::Now -
            [datetimeoffset]$script:CacheState.CollectedAt
        ).TotalSeconds

        if ($Age -gt 150 -or $Age -lt -5) {
            return
        }

        if ($null -eq $script:CacheState.Quota) {
            return
        }

        return [PSCustomObject]@{
            Timestamp = [datetimeoffset]$script:CacheState.Quota.Timestamp
            Rate = $script:CacheState.Quota.Rate
        }
    }
    finally {
        if ($Reader) {
            $Reader.Dispose()
        }
        elseif ($Stream) {
            $Stream.Dispose()
        }
    }
}

function Set-QuotaBar {
    param($Bar, [double]$Remaining)

    $Bar.Value = $Remaining

    $Color = if ($Remaining -le 20) {
        '#EF5350'
    } elseif ($Remaining -le 60) {
        '#FFB74D'
    } else {
        '#66BB6A'
    }

    $Bar.Foreground = [Windows.Media.BrushConverter]::new().
        ConvertFromString($Color)
}

function Format-Reset {
    param($Unix)

    if ($null -eq $Unix) {
        return 'Reset : inconnu'
    }

    $Date = [datetimeoffset]::FromUnixTimeSeconds(
        [long]$Unix
    ).ToLocalTime()

    return ('Reset : ' + $Date.ToString('dd/MM HH:mm'))
}

 . (Join-Path $PSScriptRoot 'ModeAlert.ps1')
$script:PolicyTitle = ''
$script:PolicyBusy = $false
$script:PolicyAllowed = $false
$Choice = $Window.FindName('CodexChoice')
function Set-CodexStatus {
    param($Data)
    $Allowed = $script:PolicyAllowed -and $Choice.IsEnabled
    $Window.FindName('CodexText').Text = $(if ($Allowed) {'CODEX AUTORISE (consigne)'} else {'CODEX INTERDIT (consigne)'})
    $Window.FindName('CodexStatus').Background = [Windows.Media.BrushConverter]::new().ConvertFromString($(if ($Allowed) {'#475569'} else {'#B91C1C'}))
    $Window.FindName('CodexStatus').ToolTip = 'Consigne locale uniquement. Aucun verrou distant.'
}
function Sync-Policy([string]$Title) {
    $script:PolicyBusy = $true
    try {
        if ($Title -ne $script:PolicyTitle) {
            $script:PolicyAllowed = $false
            $script:PolicyTitle = $Title

        }
        $Choice.IsEnabled = [bool]$Title
        $Choice.IsChecked = $script:PolicyAllowed -and [bool]$Title
    } finally { $script:PolicyBusy = $false }
    Set-CodexStatus
}
function Save-Policy {
    if ($script:PolicyBusy -or -not $Choice.IsEnabled -or -not $script:PolicyTitle) { return }
    try {
        $Allowed = [bool]$Choice.IsChecked
        $script:PolicyAllowed = $Allowed
    } catch {
        $script:PolicyAllowed = $false
        $script:PolicyBusy = $true
        $Choice.IsChecked = $false
        $script:PolicyBusy = $false
        [void][Windows.MessageBox]::Show('Consigne non enregistree. Autorisation locale annulee.')
    }
    Set-CodexStatus
}
$Choice.Add_Checked({ Save-Policy })
$Choice.Add_Unchecked({ Save-Policy })
function Show-ModeAlert([string]$Code) {
    $A = $Window.FindName('ModeAlert')
    $A.Text = switch ($Code) {
        'VERT' {'Instantané détecté — non certifié'}
        'ROUGE' {'ALERTE : mode candidat non conforme'}
        'ORANGE_MODE' {'VIGILANCE : mode candidat non conforme'}
        'ORANGE_CACHE' {'Surveillance indisponible : cache perime'}
        'ORANGE_IDENTITE' {'Surveillance indisponible : identite'}
        'ORANGE_AMBIGU' {'Mode ambigu : non verifie'}
        default {'Mode inconnu : non verifie'}
    }
    $A.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString($(if ($Code -eq 'ROUGE') {'#FF7777'} else {'#FDBA74'}))
}

function Get-QuotaAlert {
    param([double]$Remaining)

    if ($Remaining -le 0) {
        return 'QUOTA EPUISE'
    }
    if ($Remaining -le 2) {
        return 'CRITIQUE 2% - Q/R UNIQUEMENT CONSEILLE'
    }
    if ($Remaining -le 5) {
        return 'CRITIQUE 5%'
    }
    if ($Remaining -le 10) {
        return 'ECONOMIE RENFORCEE 10%'
    }
    if ($Remaining -le 20) {
        return 'VIGILANCE 20%'
    }

    return ''
}

$script:BoundHandle = $ChatHandle
$script:LastTitle = ''
function Update-Identity {
    $Label = $Window.FindName('ConversationName')
    $Mode = $Window.FindName('ModeObserved')
    $Label.Text = 'Conversation non vérifiée'
    $Window.Title = 'OpenAI Usage Monitor' 
    $Mode.Text = 'Mode affiché : non vérifié'
    $ResolvedTitle = ''
    Show-ModeAlert 'ORANGE_IDENTITE'
    try {
        $F = $IdentityCache
        if (-not $F) { $F = Join-Path $PSScriptRoot 'IDENTITE_V151.json' }
        if ((Get-Item -LiteralPath $F).Length -gt 1048576) { return }
        $D = Get-Content -LiteralPath $F -Raw | ConvertFrom-Json
        $Age = ([datetimeoffset]::Now - [datetimeoffset]$D.Date).TotalSeconds
        if ($Age -gt 75 -or $Age -lt -5) { Show-ModeAlert 'ORANGE_CACHE'; return }
        $Rows = @($D.Windows | Where-Object { $_.Verified })
        $Hit = @($Rows | Where-Object { $_.HWND -eq $script:BoundHandle })
        if ($Hit.Count -ne 1) { return }
        $script:BoundHandle = [long]$Hit[0].HWND
        $script:LastTitle = [string]$Hit[0].Title
        if ($script:LastTitle.Length -gt 512) { $script:LastTitle = $script:LastTitle.Substring(0,512) }
        $Label.Text = $script:LastTitle
        $ResolvedTitle = $script:LastTitle
        Show-ModeAlert (Get-ModeAlert -Modes @($Hit[0].Modes) -AgeSeconds $Age -TitleVerified $true)
        $Window.Title = 'OpenAI Usage Community 1.0 RC3 - ' + $script:LastTitle
        if (@($Hit[0].Modes).Count -eq 1) {
            $Mode.Text = 'Mode candidat : ' + $Hit[0].Modes[0] + ' (non vérifié)'
        }
    } catch { Show-ModeAlert 'ORANGE_INCONNU' } finally { Sync-Policy $ResolvedTitle }
}
function Update-Panel {
    Update-Identity
    try {
        $Data = Get-LatestQuota
        Set-CodexStatus $Data

        if ($null -eq $Data) {
            $UI.Updated.Text = 'Cache absent, perime ou indisponible'
            $UI.Plan.Text = 'Abonnement : inconnu'
            $UI.Quota5H.Text = '5 heures : inconnu'
            $UI.QuotaWeek.Text = 'Semaine : inconnu'
            $UI.Bar5H.Value = 0
            $UI.BarWeek.Value = 0
            $UI.Reset5H.Text = ''
            $UI.ResetWeek.Text = ''
            $UI.Credits.Text = 'Credits : inconnu'
            return
        }

        $R = $Data.Rate

        $Five = [math]::Max(0, [math]::Min(
            100, 100 - [double]$R.primary.used_percent
        ))

        $Week = [math]::Max(0, [math]::Min(
            100, 100 - [double]$R.secondary.used_percent
        ))

        $UI.Plan.Text = "Abonnement : $($R.plan_type)"
        $UI.Quota5H.Text = "5 heures : $Five % restant"
        $UI.QuotaWeek.Text = "Semaine : $Week % restant"

        Set-QuotaBar $UI.Bar5H $Five
        Set-QuotaBar $UI.BarWeek $Week

        $UI.Reset5H.Text = Format-Reset $R.primary.resets_at
        $UI.ResetWeek.Text = Format-Reset $R.secondary.resets_at

        $Balance = if ($R.credits.unlimited) {
            'Illimites'
        } elseif ($null -ne $R.credits.balance) {
            $R.credits.balance
        } else {
            'Inconnu'
        }

        $UI.Credits.Text = "Credits : $Balance"

        $Stamp = $Data.Timestamp.ToLocalTime()
        $UI.Updated.Text = 'Reception native : ' +
            $Stamp.ToString('dd/MM HH:mm:ss')

        

        if ($script:CacheState.OrdinaryUsageAllowed -eq $false) {
            $UI.Updated.Text += "`nUSAGE ORDINAIRE BLOQUE"
        }

        $T = $script:CacheState.TokenUsage

        if ($T -and $null -ne $T.lifetime_tokens) {
            $UI.Updated.Text += "`nTokens historiques : " +
                ('{0:N0}' -f [long]$T.lifetime_tokens)

            $Day = $T.daily | Select-Object -Last 1

            if ($Day) {
                $UI.Updated.Text += "`n" + $Day.date + ' : ' +
                    ('{0:N0}' -f [long]$Day.tokens)
            }
        }

        $Now = [datetimeoffset]::UtcNow

        $AgeMinutes = ($Now - $Data.Timestamp).TotalMinutes

        if ($AgeMinutes -ge 0 -and $AgeMinutes -le 10) {

            $Valid = @()

            if ($null -ne $R.primary.resets_at -and
                $Now.ToUnixTimeSeconds() -lt $R.primary.resets_at) {
                $Valid += $Five
            }

            if ($null -ne $R.secondary.resets_at -and
                $Now.ToUnixTimeSeconds() -lt $R.secondary.resets_at) {
                $Valid += $Week
            }

            if ($Valid.Count -gt 0) {

                $Remaining = ($Valid |
                    Measure-Object -Minimum).Minimum

                $Alert = Get-QuotaAlert $Remaining

                if ($Alert) {
                    $UI.Updated.Text += "`n$Alert"
                }
            }
        }

        if ($Now.ToUnixTimeSeconds() -ge $R.primary.resets_at -and
            $null -ne $R.primary.resets_at) {
            $UI.Quota5H.Text = '5 heures : a actualiser'
            $UI.Bar5H.Value = 0
        }

        if ($Now.ToUnixTimeSeconds() -ge $R.secondary.resets_at -and
            $null -ne $R.secondary.resets_at) {
            $UI.QuotaWeek.Text = 'Semaine : a actualiser'
            $UI.BarWeek.Value = 0
        }

        if (($Now - $Data.Timestamp).TotalMinutes -gt 10) {
            $UI.Updated.Text += ' - HISTORIQUE'
$UI.Quota5H.Text += ' *'
$UI.QuotaWeek.Text += ' *'
        }

        if (($null -ne $R.primary.resets_at -and
             $Now.ToUnixTimeSeconds() -ge $R.primary.resets_at) -or
            ($null -ne $R.secondary.resets_at -and
             $Now.ToUnixTimeSeconds() -ge $R.secondary.resets_at)) {
            $UI.Updated.Text += ' - reset a confirmer'
        }
    } catch {
        $UI.Updated.Text = 'Lecture temporairement indisponible'
        $UI.Plan.Text = 'Abonnement : inconnu'
        $UI.Quota5H.Text = '5 heures : inconnu'
        $UI.QuotaWeek.Text = 'Semaine : inconnu'
        $UI.Bar5H.Value = 0
        $UI.BarWeek.Value = 0
        $UI.Reset5H.Text = ''
        $UI.ResetWeek.Text = ''
        $UI.Credits.Text = 'Credits : inconnu'
    }
}

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class CodexWindowAnchor {
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    public static extern int GetWindowText(
        IntPtr hWnd, System.Text.StringBuilder text, int count);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(
        IntPtr hWnd, out uint processId);
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT {
        public int Left, Top, Right, Bottom;
    }

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(
        IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);
}
"@

function Update-Anchor {}

$AnchorTimer = [Windows.Threading.DispatcherTimer]::new()
$AnchorTimer.Interval = [timespan]::FromSeconds(1)
$AnchorTimer.Add_Tick({ Update-Anchor })

$Window.Add_ContentRendered({})

$Window.Add_Closed({
    $AnchorTimer.Stop()
    [Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvokeShutdown(
        [Windows.Threading.DispatcherPriority]::Normal
    )
})

$Window.ShowActivated = $false
# Ancrage automatique suspendu en recette

$Area = [Windows.SystemParameters]::WorkArea
$PositionFile = Join-Path $PSScriptRoot ('POSITION_' + $Conversation + '.json')
$Lock = $Window.FindName('PositionLock')

$Window.Left = $Area.Left + 10 + (290 * (($PanelIndex - 1) % [math]::Max(1,[math]::Floor($Area.Width / 290))))


$Window.Top = $Area.Top + 100

$script:Restoring = $false

function Save-Position {
    try {
        @{
            Left = $Window.Left
            Top = $Window.Top
            Locked = [bool]$Lock.IsChecked
        } | ConvertTo-Json |
            Set-Content -LiteralPath $PositionFile -Encoding UTF8
    } catch {}
}

if (Test-Path -LiteralPath $PositionFile) {
    try {
        $P = Get-Content -LiteralPath $PositionFile -Raw | ConvertFrom-Json

        $L = [Windows.SystemParameters]::VirtualScreenLeft
        $T = [Windows.SystemParameters]::VirtualScreenTop
        $W = [Windows.SystemParameters]::VirtualScreenWidth
        $H = [Windows.SystemParameters]::VirtualScreenHeight

        if ($P.Left -ge $L -and $P.Left -lt ($L+$W-30) -and
            $P.Top -ge $T -and $P.Top -lt ($T+$H-30)) {
            $Window.Left = $P.Left
            $Window.Top = $P.Top
            $Lock.IsChecked = [bool]$P.Locked
        }
    } catch {}
}

$script:FixedLeft = $Window.Left
$script:FixedTop = $Window.Top

$Lock.Add_Checked({
    $script:FixedLeft = $Window.Left
    $script:FixedTop = $Window.Top
    Save-Position
})

$Lock.Add_Unchecked({
    Save-Position
})

$Window.Add_LocationChanged({
    if ($Lock.IsChecked -and -not $script:Restoring) {
        $script:Restoring = $true
        try {
            $Window.Left = $script:FixedLeft
            $Window.Top = $script:FixedTop
        } finally {
            $script:Restoring = $false
        }
    }
})

$Window.Add_Closed({ Save-Position })

$Timer = [Windows.Threading.DispatcherTimer]::new()
$Timer.Interval = [timespan]::FromSeconds(5)
$Timer.Add_Tick({ Update-Panel })

$Window.Add_Closed({
    $Timer.Stop()
})

try {
    Update-Panel
    $Timer.Start()
    $Window.Show(); [Windows.Threading.Dispatcher]::Run()
} finally {
    $Timer.Stop()
    $Mutex.ReleaseMutex()
    $Mutex.Dispose()
}








