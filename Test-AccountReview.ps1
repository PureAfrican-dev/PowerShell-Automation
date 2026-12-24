#Requires -Version 7.0
# Deterministic smoke test; all records are fictional.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot 'Get-AccountReview.ps1'
$fixture = New-TemporaryFile
$cutoff = '2025-01-01T00:00:00Z'
$asOf = '2026-01-01T00:00:00Z'

try {
    @'
AccountId,AccountType,AccountEnabled,LastSuccessfulSignInUtc
active,Person,True,2025-08-10T09:00:00Z
boundary,Person,True,2025-01-01T00:00:00Z
stale,Person,True,2024-03-15T10:00:00Z
disabled,Person,False,2024-03-15T10:00:00Z
service,Service,True,
guest,Guest,True,2024-03-15T10:00:00Z
unknown,Other,True,
missing,Person,True,
invalid,Person,True,not-a-date
future,Person,True,2026-02-01T00:00:00Z
bad-enabled,Person,unknown,2025-12-01T00:00:00Z
'@ | Set-Content -LiteralPath $fixture.FullName -Encoding utf8

    $expected = @{
        active = 'Current'
        boundary = 'Current'
        stale = 'ReviewStale'
        disabled = 'ReviewDisabled'
        service = 'ReviewService'
        guest = 'ReviewGuest'
        unknown = 'UnknownAccountType'
        missing = 'UnknownNoSignIn'
        invalid = 'UnknownInvalidSignIn'
        future = 'ReviewFutureTimestamp'
        'bad-enabled' = 'UnknownEnabledState'
    }
    $actual = @(& $scriptPath -InputCsv $fixture.FullName -CutoffUtc $cutoff -AsOfUtc $asOf)
    if ($actual.Count -ne $expected.Count) { throw 'Unexpected result count.' }
    foreach ($record in $actual) {
        if (-not $expected.ContainsKey($record.AccountId)) { throw 'Unexpected account ID.' }
        if ($record.Status -ne $expected[$record.AccountId]) {
            throw "Unexpected status for $($record.AccountId): $($record.Status)"
        }
    }

    # A duplicated ID must stop review instead of producing conflicting findings.
    Add-Content -LiteralPath $fixture.FullName -Value 'active,Person,True,2025-08-10T09:00:00Z'
    $duplicateRejected = $false
    try {
        & $scriptPath -InputCsv $fixture.FullName -CutoffUtc $cutoff -AsOfUtc $asOf | Out-Null
    } catch {
        $duplicateRejected = $_.Exception.Message -like '*Duplicate AccountId*'
    }
    if (-not $duplicateRejected) { throw 'Duplicate ID validation failed.' }
    Write-Output 'PASS: 11 classification scenarios and duplicate-ID rejection.'
} finally {
    Remove-Item -LiteralPath $fixture.FullName -Force
}
