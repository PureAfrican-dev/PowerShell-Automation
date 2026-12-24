# PowerShell Automation | Infrastructure Operations

[![Account review validation](https://github.com/PureAfrican-dev/PowerShell-Automation/actions/workflows/validate.yml/badge.svg)](https://github.com/PureAfrican-dev/PowerShell-Automation/actions/workflows/validate.yml)

**Portfolio lab: read-only directory account review**

This independent example demonstrates a repeatable approach to account lifecycle review using PowerShell 7. It is inspired by real infrastructure administration workflows, but the implementation and test data are purpose-built for this public portfolio and contain no employer or tenant information.

## What the lab demonstrates

- Import and validate a CSV inventory, including required columns and unique account IDs.
- Normalize successful sign-in timestamps to UTC and compare them with an explicit review cutoff.
- Separate active people, potentially stale accounts, disabled identities, guests, service identities and insufficient or invalid data.
- Produce structured PowerShell objects for export, filtering and human disposition review.
- Prevent a missing sign-in value from being treated as proof of inactivity.

## Repository contents

| File | Purpose |
| --- | --- |
| [Get-AccountReview.ps1](Get-AccountReview.ps1) | Read-only classification script |
| [Test-AccountReview.ps1](Test-AccountReview.ps1) | Deterministic synthetic test harness; 11 classification cases and duplicate-ID rejection |

## Run locally (PowerShell 7+)

Clone this repository and run the offline smoke test. No Azure subscription, Graph permissions, paid services or PowerShell modules are needed.

~~~powershell
pwsh -NoProfile -File ./Test-AccountReview.ps1
~~~

Expected result: PASS: 11 classification scenarios and duplicate-ID rejection. Both Windows Server 2025 and Ubuntu 24.04 jobs passed the script parsing and synthetic smoke tests in the [initial GitHub Actions run](https://github.com/PureAfrican-dev/PowerShell-Automation/actions/runs/51499291852). This is not a production-validated tool; real directory integration and live data have not been tested.

To review your own synthetic input, save the example below as accounts.csv.

~~~csv
AccountId,AccountType,AccountEnabled,LastSuccessfulSignInUtc
example-001,Person,True,2025-09-14T10:30:00Z
example-002,Person,True,2024-04-01T12:00:00Z
example-003,Service,True,
example-004,Person,True,
~~~

~~~powershell
$findings = ./Get-AccountReview.ps1 -InputCsv ./accounts.csv -CutoffUtc '2025-01-01T00:00:00Z' -AsOfUtc '2026-01-01T00:00:00Z'
$findings | Format-Table AccountId, Status, Reason
$findings | Group-Object Status | Select-Object Name, Count
$findings | Export-Csv ./review-results.csv -NoTypeInformation
~~~

Example findings: Current, ReviewStale, ReviewService, UnknownNoSignIn. A sign-in exactly at the cutoff is classified Current, not stale. Timestamps require a timezone offset or Z. Disabled accounts, guests and service identities are flagged for separate owner or sponsor review regardless of their sign-in date.

## Operational safeguards

This script never authenticates to a directory, modifies an account, disables access, removes a license or deletes data. A result labeled Review is a candidate for investigation, not a decision. Validate identity type, authoritative activity sources, workload dependencies, retention requirements, account ownership and business approval before remediating any real finding. Sign-in data availability and retention may affect interpretation. Store any real inventory and output only in approved private locations; never commit them to a public repository.

## Profile

[Albert D. Timpo — GitHub](https://github.com/PureAfrican-dev) | [LinkedIn](https://www.linkedin.com/in/alberttimpo/)
