#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Read reference/registry/apps.yaml without a YAML dependency.

.DESCRIPTION
    The registry deliberately uses a small, predictable subset of YAML so the
    toolkit stays dependency-free. This module is the single interpretation of
    that subset.

    It used to live inside gen-docs.ps1, and resolve-app.ps1 and check-urls.ps1
    reached into gen-docs.ps1 as text, located the function by string search and
    eval'd the substring. That worked until the file was reordered — the failure
    mode was a silently empty registry, not an error. It is now a real module that
    the other scripts dot-source.

    Supported, and nothing else:

        key: value                 scalar
        key:                       nested map
        key: |                     block scalar (literal)
        key: [a, b]                inline list
        - item                     list of scalars
        - key: value               list of maps
        # comment                  anywhere

    Anything outside that is a bug in the registry, and surfaces as a parse that
    drops the line rather than a crash.

.PARAMETER Lines
    The registry, already split into lines.

.PARAMETER Path
    Read the file directly instead of passing Lines.

.EXAMPLE
    . .\lib\registry.ps1
    $doc = Read-AppRegistry -Path ..\reference\registry\apps.yaml
    $apps = @($doc['apps'])
#>
[CmdletBinding()]
param()

function ConvertTo-RegistryScalar([string]$v) {
    $v = $v.Trim()
    # Strip a trailing " # comment" that is not inside quotes. The registry uses
    # these to annotate a value; YAML itself would too.
    if ($v -notmatch '^["'']' -and $v -match '^(?<v>.*?)\s+#\s.*$') { $v = $Matches['v'].Trim() }
    if ($v -eq 'null' -or $v -eq '~') { return $null }
    if ($v -eq 'true') { return $true }
    if ($v -eq 'false') { return $false }
    if ($v -match '^\[(?<inner>.*)\]$') {
        $inner = $Matches['inner'].Trim()
        if ($inner -eq '') { return @() }
        return @($inner -split ',' | ForEach-Object { $_.Trim().Trim('"').Trim("'") })
    }
    if ($v -match '^["''](?<s>.*)["'']$') { return $Matches['s'] }
    return $v
}

function ConvertFrom-SimpleYaml {
    param([string[]]$Lines)

    $root = [ordered]@{}
    # An explicit ArrayList: PowerShell's array slicing collapses single-element
    # arrays, which silently corrupted this stack the first time it was written.
    $stack = [System.Collections.ArrayList]::new()
    [void]$stack.Add(@{ Indent = -1; Node = $root; ListKey = $null })
    $i = 0

    while ($i -lt $Lines.Count) {
        $raw = $Lines[$i]
        $i++

        if ($raw -match '^\s*#') { continue }
        if ($raw -match '^\s*$') { continue }
        if ($raw -match '^---') { continue }

        $indent = ($raw -replace '^(\s*).*$', '$1').Length
        $body = $raw.Trim()

        # Block scalar: "key: |" or "key: >" consumes following deeper lines.
        if ($body -match '^(?<k>[A-Za-z0-9_.-]+):\s*(?<style>[|>])[-+]?\s*$') {
            $key = $Matches['k']
            $block = @()
            $bodyIndent = $null
            while ($i -lt $Lines.Count) {
                $peek = $Lines[$i]
                if ($peek -match '^\s*$') { $block += ''; $i++; continue }
                $pi = ($peek -replace '^(\s*).*$', '$1').Length
                if ($pi -le $indent) { break }
                if ($null -eq $bodyIndent) { $bodyIndent = $pi }
                $block += $peek.Substring([Math]::Min($bodyIndent, $peek.Length)).TrimEnd()
                $i++
            }
            while ($block.Count -gt 0 -and $block[-1] -eq '') { $block = $block[0..($block.Count - 2)] }
            $val = ($block -join "`n").Trim()
            while ($stack.Count -gt 1 -and $stack[$stack.Count - 1].Indent -ge $indent) { $stack.RemoveAt($stack.Count - 1) }
            $stack[$stack.Count - 1].Node[$key] = $val
            continue
        }

        # List item: "- scalar" or "- key: value" (a map).
        if ($body -match '^-\s+(?<rest>.*)$') {
            $rest = $Matches['rest']
            while ($stack.Count -gt 1 -and $stack[$stack.Count - 1].Indent -ge $indent) { $stack.RemoveAt($stack.Count - 1) }
            $parent = $stack[$stack.Count - 1].Node
            $listKey = $stack[$stack.Count - 1].ListKey
            if (-not $listKey) { throw "List item with no owning key at line $i" }

            # A map item is "key: value" or "key:" — the colon must be followed by
            # a space or end-of-line, or a URL like "- https://x" would be read as
            # a key named "https".
            if ($rest -match '^(?<k>[A-Za-z0-9_.-]+):(\s+(?<v>.*)|)$') {
                $k = $Matches['k']
                $v = if ($Matches.ContainsKey('v')) { $Matches['v'] } else { '' }
                $item = [ordered]@{}
                [void]$parent[$listKey].Add($item)
                [void]$stack.Add(@{ Indent = $indent; Node = $item; ListKey = $null })
                if ($v -eq '') {
                    $child = [ordered]@{}
                    $item[$k] = $child
                    $stack[$stack.Count - 1] = @{ Indent = $indent; Node = $child; ListKey = $null }
                } else {
                    $item[$k] = ConvertTo-RegistryScalar $v
                }
            } else {
                [void]$parent[$listKey].Add((ConvertTo-RegistryScalar $rest))
            }
            continue
        }

        if ($body -match '^(?<k>[A-Za-z0-9_.-]+):\s*(?<v>.*)$') {
            $key = $Matches['k']
            $val = $Matches['v'].Trim()

            while ($stack.Count -gt 1 -and $stack[$stack.Count - 1].Indent -ge $indent) { $stack.RemoveAt($stack.Count - 1) }
            $node = $stack[$stack.Count - 1].Node

            if ($val -eq '') {
                # Nested map, or the header of a list. Peek to decide.
                $j = $i
                while ($j -lt $Lines.Count -and ($Lines[$j] -match '^\s*$' -or $Lines[$j] -match '^\s*#')) { $j++ }
                $isList = ($j -lt $Lines.Count) -and ($Lines[$j].Trim() -match '^-\s+')
                if ($isList) {
                    $node[$key] = [System.Collections.ArrayList]@()
                    [void]$stack.Add(@{ Indent = $indent; Node = $node; ListKey = $key })
                } else {
                    $child = [ordered]@{}
                    $node[$key] = $child
                    [void]$stack.Add(@{ Indent = $indent; Node = $child; ListKey = $null })
                }
            } else {
                $node[$key] = ConvertTo-RegistryScalar $val
            }
            continue
        }
    }

    # The comma keeps a single-key document from unrolling into a scalar on return.
    return ,$root
}

function Read-AppRegistry {
    <#
        Parse the registry file and return the document. One read, one parse.
        Throws with the path when the file is missing or yields no apps, because
        an empty registry is never a valid outcome and silently continuing is how
        a broken parse reached production once already.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path $Path)) { throw "Registry not found: $Path" }

    $yaml = [System.IO.File]::ReadAllText($Path)
    $doc = ConvertFrom-SimpleYaml -Lines ($yaml -split "`r?`n")

    # @($null) has Count 1 in PowerShell, and a bare "apps:" with no entries parses
    # to an empty OrderedDictionary that also reports Count 1. A naive count check
    # therefore passes in both corrupt cases. Validate the shape explicitly.
    if (-not $doc.Contains('apps')) {
        throw "Registry at $Path has no 'apps:' block. The file is corrupt, or the YAML subset reader needs updating."
    }

    $rawApps = $doc['apps']
    if ($null -eq $rawApps) {
        throw "Registry at $Path has an empty 'apps:' block."
    }
    if ($rawApps -is [System.Collections.IDictionary]) {
        throw "Registry at $Path has an 'apps:' block with no list items (parsed as a map of $($rawApps.Count) key(s))."
    }

    $apps = @($rawApps)
    if ($apps.Count -eq 0) {
        throw "Registry at $Path parsed to zero apps. The file is corrupt, or the YAML subset reader needs updating."
    }
    return $doc
}

function Get-RegistryPath {
    param([string]$Override)

    if ($Override) { return [System.IO.Path]::GetFullPath($Override) }
    return [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..' '..' 'reference' 'registry' 'apps.yaml'))
}
