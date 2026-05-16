---
name: tokensqueeze-nuget-extractor
description: Scans all .csproj files in the workspace, extracts public type information from installed NuGet packages using reflection, and writes compressed summaries to .research/nuget/. Run at project setup or after adding packages.
---

# NuGet Type Extractor

Pre-populates `.research/nuget/` with type information for all NuGet packages referenced in the workspace. This allows Planner, Designer, and Coder to look up package APIs from the local cache instead of fetching web documentation.

## When to Use

- When starting a new project (run once after `dotnet restore`)
- After adding a new NuGet package (`dotnet add package ...`)
- When the Researcher agent reports a cache miss for a NuGet package

## What It Does

1. Finds all `.csproj` files in the current workspace
2. Parses `<PackageReference>` elements from each file
3. Runs `nuget-extract.ps1` for each unique package
4. Writes one `.md` file per package to `.research/nuget/`
5. Reports which packages were extracted and which failed

## Execution

Run the following PowerShell script to extract all packages:

```powershell
# Find all .csproj files and extract their NuGet package references
$projects = Get-ChildItem -Path . -Filter "*.csproj" -Recurse
$packages = $projects | ForEach-Object {
    [xml]$csproj = Get-Content $_.FullName
    $csproj.SelectNodes("//PackageReference") | ForEach-Object {
        $_.GetAttribute("Include")
    }
} | Sort-Object -Unique | Where-Object { $_ -ne '' }

Write-Host "Found $($packages.Count) unique packages across $($projects.Count) project(s):`n"
$packages | ForEach-Object { Write-Host "  - $_" }
Write-Host ""

$results = @{ Success = @(); Failed = @() }
foreach ($pkg in $packages) {
    try {
        & (Join-Path $PSScriptRoot "tokensqueeze-nuget-extract.ps1") -PackageName $pkg
        $results.Success += $pkg
    } catch {
        Write-Warning "Failed to extract '$pkg': $_"
        $results.Failed += $pkg
    }
}

Write-Host "`n=== Results ==="
Write-Host "Extracted: $($results.Success.Count) packages"
if ($results.Failed.Count -gt 0) {
    Write-Host "Failed: $($results.Failed -join ', ')"
    Write-Host "Failed packages may not be locally installed. The Researcher agent will attempt web fallback for these."
}
```

## Output

One file per package at `.research/nuget/<PackageName>.md`:

```markdown
---
topic: Dapper
type: nuget
version: 2.1.35
fetched: 2026-05-10
source: local-reflection
token-count: 287
---

# Dapper v2.1.35

### SqlMapper [static class]
- static IEnumerable<T> Query<T>(IDbConnection cnn, string sql, ...)
- static int Execute(IDbConnection cnn, string sql, ...)
...
```

## Notes

- Packages that aren't in the local NuGet cache (`~/.nuget/packages/`) will be skipped with a warning
- Run `dotnet restore` first if packages are missing from the cache
- The `.research/nuget/` directory is gitignored — re-run this skill when onboarding on a new machine
