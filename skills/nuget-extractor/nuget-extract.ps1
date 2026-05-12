#Requires -Version 7.0
<#
.SYNOPSIS
    Extracts public type information from an installed NuGet package using .NET reflection.
    Writes a compressed summary (<=400 tokens) to .research/nuget/<PackageName>.md.

.PARAMETER PackageName
    The NuGet package name to extract (e.g. "Dapper", "Newtonsoft.Json").

.PARAMETER OutputDir
    Directory to write the output .md file. Defaults to ".research/nuget".

.PARAMETER MaxTokens
    Token budget for the summary content (excluding frontmatter). Defaults to 400.
    Estimate: 1 token ~= 4 characters.
#>
param(
    [Parameter(Mandatory)]
    [string]$PackageName,

    [string]$OutputDir = ".research/nuget",

    [int]$MaxTokens = 400
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Find-PackageDll {
    param([string]$PackageName)

    $nugetCache = Join-Path $env:USERPROFILE ".nuget\packages"

    if (-not (Test-Path $nugetCache)) {
        throw "NuGet cache not found at '$nugetCache'. Ensure .NET SDK is installed."
    }

    # Case-insensitive exact match first, then prefix match
    $packageDir = Get-ChildItem -Path $nugetCache -Directory |
        Where-Object { $_.Name -ieq $PackageName } |
        Select-Object -First 1

    if (-not $packageDir) {
        $packageDir = Get-ChildItem -Path $nugetCache -Directory |
            Where-Object { $_.Name -ilike "$PackageName*" } |
            Select-Object -First 1
    }

    if (-not $packageDir) {
        throw "Package '$PackageName' not found in NuGet cache at '$nugetCache'."
    }

    # Select the highest semantic version directory
    $latestVersion = Get-ChildItem -Path $packageDir.FullName -Directory |
        Sort-Object {
            try { [System.Version]($_.Name -replace '[^0-9.]', '') }
            catch { [System.Version]"0.0.0" }
        } -Descending |
        Select-Object -First 1

    if (-not $latestVersion) {
        throw "No version directories found under '$($packageDir.FullName)'."
    }

    # Prefer modern TFMs in this order
    $preferredTfms = @('net8.0', 'net7.0', 'net6.0', 'net5.0', 'netstandard2.1', 'netstandard2.0')

    $dll = $null
    foreach ($tfm in $preferredTfms) {
        $candidate = Join-Path $latestVersion.FullName "lib\$tfm\$PackageName.dll"
        if (Test-Path $candidate) {
            $dll = Get-Item $candidate
            break
        }
    }

    if (-not $dll) {
        # Fallback: any DLL named after the package
        $dll = Get-ChildItem -Path $latestVersion.FullName -Filter "$PackageName.dll" -Recurse |
            Select-Object -First 1
    }

    if (-not $dll) {
        throw "No DLL found for '$PackageName' in '$($latestVersion.FullName)'."
    }

    return @{ Dll = $dll; Version = $latestVersion.Name }
}

function Format-TypeEntry {
    param([System.Type]$Type)

    $lines = [System.Collections.Generic.List[string]]::new()

    $kind = if ($Type.IsInterface)       { "interface" }
            elseif ($Type.IsEnum)        { "enum" }
            elseif ($Type.IsAbstract)    { "abstract class" }
            else                          { "class" }

    $lines.Add("### $($Type.Name) [$kind]")

    if ($Type.IsEnum) {
        $values = [System.Enum]::GetNames($Type) | Select-Object -First 12
        $lines.Add("Values: $($values -join ', ')")
        return $lines -join "`n"
    }

    # Public methods declared on this type (exclude property accessors and Object members)
    $objectMethods = [System.Object].GetMethods() | ForEach-Object { $_.Name }
    $methods = $Type.GetMethods(
        [System.Reflection.BindingFlags]::Public -bor
        [System.Reflection.BindingFlags]::Instance -bor
        [System.Reflection.BindingFlags]::Static
    ) | Where-Object {
        $_.DeclaringType -eq $Type -and
        -not $_.IsSpecialName -and
        $_.Name -notin $objectMethods
    } | Select-Object -First 8

    foreach ($method in $methods) {
        $params = ($method.GetParameters() | ForEach-Object {
            "$($_.ParameterType.Name) $($_.Name)"
        }) -join ', '
        $static = if ($method.IsStatic) { "static " } else { "" }
        $lines.Add("- ${static}$($method.ReturnType.Name) $($method.Name)($params)")
    }

    # Public properties declared on this type
    $props = $Type.GetProperties(
        [System.Reflection.BindingFlags]::Public -bor
        [System.Reflection.BindingFlags]::Instance
    ) | Where-Object { $_.DeclaringType -eq $Type } | Select-Object -First 8

    foreach ($prop in $props) {
        $access = if ($prop.CanRead -and $prop.CanWrite) { "{ get; set; }" }
                  elseif ($prop.CanRead)                  { "{ get; }" }
                  else                                     { "{ set; }" }
        $lines.Add("- $($prop.PropertyType.Name) $($prop.Name) $access")
    }

    return $lines -join "`n"
}

function Get-EstimatedTokenCount {
    param([string]$Text)
    return [int]($Text.Length / 4)
}

# ── Main ─────────────────────────────────────────────────────────────────────

$found   = Find-PackageDll -PackageName $PackageName
$dll     = $found.Dll
$version = $found.Version

Write-Host "Loading: $($dll.FullName)"
$assembly = [System.Reflection.Assembly]::LoadFrom($dll.FullName)

# Sort: interfaces first, then abstract classes, then concrete classes, then enums
$exportedTypes = $assembly.GetExportedTypes() |
    Where-Object { $_.IsPublic -and -not $_.IsNested } |
    Sort-Object {
        if ($_.IsInterface)    { 0 }
        elseif ($_.IsAbstract) { 1 }
        elseif ($_.IsEnum)     { 3 }
        else                   { 2 }
    }

$contentLines = [System.Collections.Generic.List[string]]::new()
$trimmed = $false

foreach ($type in $exportedTypes) {
    $entry     = Format-TypeEntry -Type $type
    $candidate = ($contentLines + @($entry)) -join "`n`n"
    if ((Get-EstimatedTokenCount $candidate) -gt $MaxTokens) {
        $trimmed = $true
        break
    }
    $contentLines.Add($entry)
}

$content = $contentLines -join "`n`n"
if ($trimmed) { $content += "`n`n_(remaining types trimmed to stay within token budget)_" }

$tokenCount = Get-EstimatedTokenCount $content

$output = @"
---
topic: $PackageName
type: nuget
version: $version
fetched: $(Get-Date -Format 'yyyy-MM-dd')
source: local-reflection
token-count: $tokenCount
---

# $PackageName v$version

$content
"@

# Write output
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
}
$outPath = Join-Path $OutputDir "$PackageName.md"
Set-Content -Path $outPath -Value $output -Encoding UTF8

Write-Host "Written: $outPath ($tokenCount estimated tokens)"
