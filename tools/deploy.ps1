<#
.SYNOPSIS
    Publish the built reader (site/public/) to Cloudflare Pages.

.DESCRIPTION
    Uploads site/public/ with Cloudflare's wrangler tool (run through npx, nothing to install
    besides Node.js). Only files that changed since the last deploy are uploaded, so after
    the first deploy an update takes seconds. Wrangler runs inside site/, so its cache
    (site/.wrangler) stays with the site.

    First time only: run  npx wrangler login  and approve access in the browser.

.EXAMPLE
    .\tools\deploy.ps1                 # upload site/public/ as it is
.EXAMPLE
    .\tools\deploy.ps1 -Build          # python perseus.py build --public, then upload
.EXAMPLE
    .\tools\deploy.ps1 -Update         # python perseus.py update (download + convert + build), then upload
.EXAMPLE
    .\tools\deploy.ps1 -Check          # only check site/public/ against Cloudflare's limits, upload nothing
#>
param(
    [switch]$Build,
    [switch]$Update,
    [switch]$Check,
    [string]$Project = 'neoperseus'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
Set-Location $Root
$Public = 'site/public'
$wrangler = @('--yes', 'wrangler@4')

function Run([string]$exe, [string[]]$argv) {
    & $exe @argv
    if ($LASTEXITCODE -ne 0) { throw "$exe $($argv -join ' ') failed (exit $LASTEXITCODE)" }
}

# 1. build
if ($Update)    { Run python @('perseus.py', 'update'); Run python @('perseus.py', 'build', '--public') }
elseif ($Build) { Run python @('perseus.py', 'build', '--public') }

# 2. check site/public/ against Cloudflare Pages' free-plan limits
if (-not (Test-Path "$Public/index.html")) { throw "$Public/index.html not found. Build first: .\tools\deploy.ps1 -Build" }
if (Test-Path "$Public/_local") { throw "$Public was built for this computer (it has the catalog page). Rebuild the public version: .\tools\deploy.ps1 -Build" }
if (Test-Path "$Public/_private") { throw "$Public was built with private texts (they must not be published). Rebuild without them: .\tools\deploy.ps1 -Build" }
if (-not (Test-Path "$Public/dict/READY")) {
    Write-Warning "Dictionaries are missing ($Public/dict/READY). The dictionary panel will be empty. Run: python perseus.py dictionaries"
}
if (-not (Test-Path "$Public/fonts")) { throw "$Public/fonts is missing: the site would have no fonts. Rebuild: .\tools\deploy.ps1 -Build" }
$files = Get-ChildItem $Public -Recurse -File
$largest = $files | Sort-Object Length -Descending | Select-Object -First 1
$totalMB = [math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB)
'{0:N0} files, {1:N0} MB; largest {2} ({3:N1} MB)' -f $files.Count, $totalMB,
    $largest.FullName.Substring((Resolve-Path $Public).Path.Length + 1), ($largest.Length / 1MB)
if ($files.Count -gt 20000) { throw "Cloudflare Pages allows 20,000 files per site; $Public has $($files.Count)." }
$tooBig = $files | Where-Object Length -gt 25MB
if ($tooBig) { throw "Cloudflare Pages allows 25 MB per file. Too big:`n$($tooBig.FullName -join "`n")" }
if ($Check) { 'Check passed; nothing uploaded.'; return }

# 3. create the Pages project on first use (wrangler runs inside site/)
Push-Location site
try {
    $list = & npx @wrangler pages project list 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "Could not reach Cloudflare. Logged in? Run: npx wrangler login`n$list" }
    if ($list -notmatch "(?m)\b$([regex]::Escape($Project))\b") {
        "Creating Cloudflare Pages project '$Project'..."
        Run npx ($wrangler + @('pages', 'project', 'create', $Project, '--production-branch', 'main'))
    }

    # 4. upload
    Run npx ($wrangler + @('pages', 'deploy', 'public', '--project-name', $Project, '--branch', 'main', '--commit-dirty=true'))
} finally {
    Pop-Location
}

# SIG # Begin signature block
# MIIFpwYJKoZIhvcNAQcCoIIFmDCCBZQCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBvBxrvlsH4fvmu
# VdDrc0PKEYH1dckTfMcnwzfriRGQa6CCAxYwggMSMIIB+qADAgECAhAmKk4jFyy3
# m035OJRvnShHMA0GCSqGSIb3DQEBCwUAMCExHzAdBgNVBAMMFkRldWxzbyAoR3Jh
# bnQgTGV1bmluZykwHhcNMjYxMTMwMDAwNjA3WhcNMjcxMTMwMDAyNjA3WjAhMR8w
# HQYDVQQDDBZEZXVsc28gKEdyYW50IExldW5pbmcpMIIBIjANBgkqhkiG9w0BAQEF
# AAOCAQ8AMIIBCgKCAQEA17qSeiYNhg95MgydBC3yQiC1JDKq3+XW0jfNS7xoi4H5
# y6TcGw3LEtlsEmNR2sHaiJaUfbYMdzlIY8tVWZNYNVtxEtkSWMBeS0i3HuN9kmUo
# PHyNaCRfuG1QtoGo3x6sVT92HxEtpmdMQT5dUpPAcULGfIySOwvCVoJr0qxdkdqr
# UaqjHg+YZclyu3GUSa8KfRogLx4bphoktMw2ezctMi8KOQ+ID41l3t7K92NltPRR
# oPm8GI1FKqbG/uasUpVM1Ima6hOkplnSX+A8EdK6Qm9PSFzSTPoBc0yoJbrFWsVu
# 1Kp8FBXOLE0xA90SfW+fBXb6cEUtxZr/Qp2jnYpOeQIDAQABo0YwRDAOBgNVHQ8B
# Af8EBAMCB4AwEwYDVR0lBAwwCgYIKwYBBQUHAwMwHQYDVR0OBBYEFLlL/5pOp0aD
# he7Rt05lTM3FGZHbMA0GCSqGSIb3DQEBCwUAA4IBAQB8mAoJr/p1PPI1xfnxcYwq
# dGZA/eJPCL2LrlUrkxAeX3Mrz0UjgXmHmUq0HLYTbeuXJEhjX1A9oheYCGXUU6ma
# tnvq9umcPiu2R29M81CkfmKV14KQ8wyCF/ir3mf81FxpgB7nSBPRLBl61WLM487E
# YlBtcBhqfPifC+rtbU3RuEFIdMGOHCt04HwSQxXcLwNcZf18zDx5PaBr6IaegmEI
# Zyevq5BnFHvPo7mjA8ao6/fP/ITZsccugBNObiBbygDAkM8zOKFp+UCxv+AaFk2n
# 5uhzX0Tf5bzisitgAA+qnxfFDtt8QlTrGCSXZAKYOnu/TLGKO86q8FCCSB+UxugQ
# MYIB5zCCAeMCAQEwNTAhMR8wHQYDVQQDDBZEZXVsc28gKEdyYW50IExldW5pbmcp
# AhAmKk4jFyy3m035OJRvnShHMA0GCWCGSAFlAwQCAQUAoIGEMBgGCisGAQQBgjcC
# AQwxCjAIoAKAAKECgAAwGQYJKoZIhvcNAQkDMQwGCisGAQQBgjcCAQQwHAYKKwYB
# BAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIP0CTIhkCVo6
# TpYzuqwer4dWMRFbiFkhMMgkuREHYF9gMA0GCSqGSIb3DQEBAQUABIIBAM8jIxb0
# 4tZ9dqKpey3wFAZjW71CP1ds9Akz968p1tpaK9+kDJ889EKN+cUSIYScZM4dZkAf
# dkNri4sY+G4gdYRDjqsO9+GlG9/Km6rT0sGhJmYhqptjnVNxmN5xg89KFe1bRfve
# 5hRGvEqe5yaSrqnMnSPK9VmCtEcG1JHNKpae7IhrZ2//WTIuBvs1b0YsFNVEj2LO
# XbqqOfOw+5dFOQl7atQRBSSja1d3mNThJwGVoYh0GJ0RZ9zYfsbIKVWTHemh2N02
# 9fQqu6At3URW7d7NmcsST0ipAqNWxMGFi9H+Kn24v/LEXl/ealBEU55qFZPwQUzH
# Kw/pn0525+/+ubk=
# SIG # End signature block
