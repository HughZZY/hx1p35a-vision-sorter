# Shared strict validator. A completed TD flow is distinct from timing closure.
function Get-FinalTimingValidation {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ReportPath)
    $issues = [Collections.Generic.List[string]]::new()
    $result = [ordered]@{
        SchemaVersion = 1
        Qualified = $false
        Scope = 'Routed setup and hold under the supplied design constraints; not board validation'
        Report = [IO.Path]::GetFileName($ReportPath)
        ReportSHA256 = $null
        Confidence = $null
        Corners = $null
        CoveragePercent = $null
        SetupWNSns = $null
        SetupTNSns = $null
        HoldWNSns = $null
        HoldTNSns = $null
        Issues = @()
    }
    if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf)) {
        $issues.Add('Final timing report is missing')
    } else {
        $report = [IO.File]::ReadAllText($ReportPath)
        $result.ReportSHA256 = (Get-FileHash -LiteralPath $ReportPath -Algorithm SHA256).Hash
        if ($report -match '(?m)^Confidence\s*:\s*Routed\s*$') { $result.Confidence = 'Routed' }
        else { $issues.Add('Report must have Routed confidence') }
        if ($report -match '(?m)^Check Corner\s*:\s*Both \(Slow and Fast\)\s*$' -and
            $report -match '(?m)^Slow\s*\|\s+yes\s+yes\s*$' -and
            $report -match '(?m)^Fast\s*\|\s+yes\s+yes\s*$') { $result.Corners = 'Slow and Fast; max and min checked' }
        else { $issues.Add('Both slow and fast corners must include max and min checks') }
        $coverage = [regex]::Match($report, '(?m)^STA coverage\s*:\s*([0-9]+(?:\.[0-9]+)?)%\s*$')
        if ($coverage.Success) { $result.CoveragePercent = [decimal]::Parse($coverage.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture) }
        else { $issues.Add('STA coverage field is missing or malformed') }
        $number = '([+-]?[0-9]+(?:\.[0-9]+)?)'
        foreach ($kind in @('Setup','Hold')) {
            $letter = if ($kind -eq 'Setup') { 'S' } else { 'H' }
            $matches = [regex]::Matches($report, '(?m)^\s*' + $letter + 'WNS:\s*' + $number + 'ns,\s*' + $letter + 'TNS:\s*' + $number + 'ns\s*$')
            if ($matches.Count -ne 1) { $issues.Add("Exactly one valid $kind WNS/TNS summary is required"); continue }
            $wns = [decimal]::Parse($matches[0].Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture)
            $tns = [decimal]::Parse($matches[0].Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture)
            $result[$kind + 'WNSns'] = $wns
            $result[$kind + 'TNSns'] = $tns
            if ($wns -lt 0 -or $tns -ne 0) { $issues.Add("$kind timing is not closed: WNS=$wns ns, TNS=$tns ns") }
        }
    }
    $result.Qualified = ($issues.Count -eq 0)
    $result.Issues = @($issues.ToArray())
    [pscustomobject]$result
}
