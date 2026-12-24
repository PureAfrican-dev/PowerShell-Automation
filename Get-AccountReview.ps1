<#
.SYNOPSIS
    Classifies synthetic or locally exported directory records for manual review.
.DESCRIPTION
    Offline, read-only portfolio lab. It does not connect to a tenant, change
    account state, remove licenses, or delete accounts. A finding is not approval
    to take action. Input timestamps must include a UTC offset or Z.
.EXAMPLE
    .\Get-AccountReview.ps1 -InputCsv .\accounts.csv -CutoffUtc '2025-01-01T00:00:00Z'
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $InputCsv,
    [Parameter(Mandatory)] [DateTimeOffset] $CutoffUtc,
    [DateTimeOffset] $AsOfUtc = [DateTimeOffset]::UtcNow
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$cutoff = $CutoffUtc.ToUniversalTime()
$asOf = $AsOfUtc.ToUniversalTime()
if ($cutoff -gt $asOf) { throw 'CutoffUtc must not be later than AsOfUtc.' }
if (-not (Test-Path -LiteralPath $InputCsv -PathType Leaf)) {
    throw 'Input CSV does not exist or is not a file.'
}

$rows = @(Import-Csv -LiteralPath $InputCsv)
if ($rows.Count -eq 0) { throw 'The input CSV contains no records.' }
$required = @('AccountId', 'AccountType', 'AccountEnabled', 'LastSuccessfulSignInUtc')
$columns = @($rows[0].PSObject.Properties.Name)
foreach ($column in $required) {
    if ($column -notin $columns) { throw "Missing required column: $column" }
}

$ids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$results = [System.Collections.Generic.List[object]]::new()
foreach ($row in $rows) {
    $id = ([string] $row.AccountId).Trim()
    if ([string]::IsNullOrWhiteSpace($id)) { throw 'AccountId cannot be empty.' }
    if (-not $ids.Add($id)) { throw 'Duplicate AccountId detected; deduplicate input first.' }

    $kind = ([string] $row.AccountType).Trim().ToLowerInvariant()
    $enabled = $false
    $enabledKnown = [bool]::TryParse(([string] $row.AccountEnabled).Trim(), [ref] $enabled)
    $rawDate = ([string] $row.LastSuccessfulSignInUtc).Trim()
    $signIn = [DateTimeOffset]::MinValue
    $dateKnown = $false
    if ($rawDate -match '(?:Z|[+-]\d{2}:\d{2})$') {
        $dateKnown = [DateTimeOffset]::TryParse(
            $rawDate,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None,
            [ref] $signIn
        )
    }
    $enabledValue = $null
    if ($enabledKnown) { $enabledValue = $enabled }
    $signInValue = $null
    if ($dateKnown) { $signInValue = $signIn.ToUniversalTime().ToString('o') }

    if (-not $enabledKnown) {
        $status = 'UnknownEnabledState'; $reason = 'Expected True or False.'
    } elseif (-not $enabled) {
        $status = 'ReviewDisabled'; $reason = 'Account is already disabled; verify retention needs.'
    } elseif ($kind -eq 'service') {
        $status = 'ReviewService'; $reason = 'Service identity requires owner and dependency review.'
    } elseif ($kind -eq 'guest') {
        $status = 'ReviewGuest'; $reason = 'Guest identity requires sponsor and access review.'
    } elseif ($kind -ne 'person') {
        $status = 'UnknownAccountType'; $reason = 'Expected Person, Service, or Guest.'
    } elseif ([string]::IsNullOrWhiteSpace($rawDate)) {
        $status = 'UnknownNoSignIn'; $reason = 'Missing activity is not proof of inactivity.'
    } elseif (-not $dateKnown) {
        $status = 'UnknownInvalidSignIn'; $reason = 'Invalid timestamp or missing UTC offset.'
    } elseif ($signIn -gt $asOf) {
        $status = 'ReviewFutureTimestamp'; $reason = 'Sign-in is later than the reference time.'
    } elseif ($signIn -lt $cutoff) {
        $status = 'ReviewStale'; $reason = 'Last successful sign-in is before the cutoff.'
    } else {
        $status = 'Current'; $reason = 'Last successful sign-in is at or after the cutoff.'
    }

    $results.Add([pscustomobject]@{
        AccountId = $id
        AccountType = $kind
        AccountEnabled = $enabledValue
        LastSuccessfulSignInUtc = $signInValue
        Status = $status
        Reason = $reason
        CutoffUtc = $cutoff.ToString('o')
        AsOfUtc = $asOf.ToString('o')
    })
}

$results.ToArray()
