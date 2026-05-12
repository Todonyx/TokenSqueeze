#Requires -Version 7.0
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
<#
    Tests for nuget-extract.ps1
    Requires at least one of these packages in the local NuGet cache (~/.nuget/packages/):
      Newtonsoft.Json, Dapper, or Serilog
    Install via: dotnet add package Newtonsoft.Json  (in any .NET project)
#>

# Plain variable evaluated at discovery time — controls -Skip on Describe blocks
$nugetCache     = Join-Path $env:USERPROFILE ".nuget\packages"
$detectedPackage = (Get-ChildItem $nugetCache -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -iin @('newtonsoft.json', 'dapper', 'serilog') } |
    Select-Object -First 1).Name

BeforeAll {
    $script:ScriptPath = Resolve-Path "$PSScriptRoot/../skills/nuget-extractor/nuget-extract.ps1"
    $script:OutputDir  = Join-Path $TestDrive "research\nuget"
    New-Item -ItemType Directory -Force -Path $script:OutputDir | Out-Null
    # Re-detect inside BeforeAll so $script: vars are in Pester's scope
    $script:KnownPackage = (Get-ChildItem (Join-Path $env:USERPROFILE ".nuget\packages") -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -iin @('newtonsoft.json', 'dapper', 'serilog') } |
        Select-Object -First 1).Name
}

Describe "Error handling" {
    It "throws a clear message when package is not in the NuGet cache" {
        { & $script:ScriptPath -PackageName "NoSuchPackage_XYZ_99999" -OutputDir $script:OutputDir } |
            Should -Throw "*not found in NuGet cache*"
    }
}

Describe "Output file format" -Skip:(-not $detectedPackage) {
    BeforeAll {
        & $script:ScriptPath -PackageName $script:KnownPackage -OutputDir $script:OutputDir
        $script:OutFile = Join-Path $script:OutputDir "$($script:KnownPackage).md"
    }

    It "creates the output file" {
        $script:OutFile | Should -Exist
    }

    It "starts with a YAML frontmatter block" {
        $content = Get-Content $script:OutFile -Raw
        $content | Should -Match "^---"
    }

    It "frontmatter contains required fields" {
        $content = Get-Content $script:OutFile -Raw
        $content | Should -Match "topic: $([regex]::Escape($script:KnownPackage))"
        $content | Should -Match "type: nuget"
        $content | Should -Match "fetched: \d{4}-\d{2}-\d{2}"
        $content | Should -Match "source: local-reflection"
        $content | Should -Match "token-count: \d+"
    }

    It "token-count is within the 400-token budget" {
        $content  = Get-Content $script:OutFile -Raw
        $rawCount = [regex]::Match($content, "token-count: (\d+)").Groups[1].Value
        [int]$rawCount | Should -BeLessOrEqual 400
    }

    It "contains at least one type entry" {
        $content = Get-Content $script:OutFile -Raw
        $content | Should -Match "### .+ \[(interface|class|abstract class|enum)\]"
    }
}

Describe "Idempotency" -Skip:(-not $detectedPackage) {
    It "overwrites existing file without error on second run" {
        { & $script:ScriptPath -PackageName $script:KnownPackage -OutputDir $script:OutputDir } |
            Should -Not -Throw
        (Join-Path $script:OutputDir "$($script:KnownPackage).md") | Should -Exist
    }
}


Describe "Error handling" {
    It "throws a clear message when package is not in the NuGet cache" {
        { & $script:ScriptPath -PackageName "NoSuchPackage_XYZ_99999" -OutputDir $script:OutputDir } |
            Should -Throw "*not found in NuGet cache*"
    }
}

Describe "Output file format" -Skip:(-not $script:KnownPackage) {
    BeforeAll {
        & $script:ScriptPath -PackageName $script:KnownPackage -OutputDir $script:OutputDir
        $script:OutFile = Join-Path $script:OutputDir "$($script:KnownPackage).md"
    }

    It "creates the output file" {
        $script:OutFile | Should -Exist
    }

    It "starts with a YAML frontmatter block" {
        $content = Get-Content $script:OutFile -Raw
        $content | Should -Match "^---"
    }

    It "frontmatter contains required fields" {
        $content = Get-Content $script:OutFile -Raw
        $content | Should -Match "topic: $([regex]::Escape($script:KnownPackage))"
        $content | Should -Match "type: nuget"
        $content | Should -Match "fetched: \d{4}-\d{2}-\d{2}"
        $content | Should -Match "source: local-reflection"
        $content | Should -Match "token-count: \d+"
    }

    It "token-count is within the 400-token budget" {
        $content  = Get-Content $script:OutFile -Raw
        $rawCount = [regex]::Match($content, "token-count: (\d+)").Groups[1].Value
        [int]$rawCount | Should -BeLessOrEqual 400
    }

    It "contains at least one type entry" {
        $content = Get-Content $script:OutFile -Raw
        $content | Should -Match "### .+ \[(interface|class|abstract class|enum)\]"
    }
}

Describe "Idempotency" -Skip:(-not $script:KnownPackage) {
    It "overwrites existing file without error on second run" {
        { & $script:ScriptPath -PackageName $script:KnownPackage -OutputDir $script:OutputDir } |
            Should -Not -Throw
        (Join-Path $script:OutputDir "$($script:KnownPackage).md") | Should -Exist
    }
}
