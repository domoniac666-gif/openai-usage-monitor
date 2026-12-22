function Get-ModeAlert {
    param(
        [string[]]$Modes,
        [double]$AgeSeconds,
        [bool]$TitleVerified = $true
    )

    if (-not $TitleVerified) {
        return 'ORANGE_IDENTITE'
    }

    if ($AgeSeconds -gt 75 -or $AgeSeconds -lt -5) {
        return 'ORANGE_CACHE'
    }

    $Unique = @(
        $Modes |
        Where-Object {
            -not [string]::IsNullOrWhiteSpace($_)
        } |
        ForEach-Object { $_.Trim() } |
        Sort-Object -Unique
    )

    if ($Unique.Count -eq 0) {
        return 'ORANGE_INCONNU'
    }

    if ($Unique.Count -gt 1) {
        return 'ORANGE_AMBIGU'
    }

    switch ($Unique[0]) {
        'Instantané' { return 'VERT' }
        'Instant'    { return 'VERT' }
        'Minimal'    { return 'ORANGE_MODE' }
        'Moyen'      { return 'ROUGE' }
        'Medium'     { return 'ROUGE' }
        'Élevé'      { return 'ROUGE' }
        'High'       { return 'ROUGE' }
        'Très élevé' { return 'ROUGE' }
        'Extra High' { return 'ROUGE' }
        'Max'        { return 'ROUGE' }
        'Ultra'      { return 'ROUGE' }
        default      { return 'ORANGE_INCONNU' }
    }
}
