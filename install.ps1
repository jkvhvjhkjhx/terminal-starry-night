# Starry Night for Windows Terminal: installer
# Usage: irm https://raw.githubusercontent.com/jkvhvjhkjhx/terminal-starry-night/main/install.ps1 | iex
# Uninstall: restore the settings.json.backup-* file this script creates.

& {
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/jkvhvjhkjhx/terminal-starry-night/main/starry.hlsl'

    # Find settings.json (Store, Preview, unpackaged, Scoop). STARRY_SETTINGS overrides.
    if ($env:STARRY_SETTINGS) {
        $found = @($env:STARRY_SETTINGS)
    } else {
        $found = @(
            "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
            "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"
            "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
            "$env:USERPROFILE\scoop\apps\windows-terminal\current\settings\settings.json"
        ) | Where-Object { Test-Path $_ }
    }
    if (-not $found) {
        Write-Host 'Windows Terminal settings.json not found. Open Windows Terminal once, then run again.' -ForegroundColor Red
        return
    }

    $dir = Join-Path $env:USERPROFILE '.config\terminal'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $shader = Join-Path $dir 'starry.hlsl'
    Invoke-WebRequest $url -OutFile $shader -UseBasicParsing
    Write-Host "Shader saved to $shader"

    foreach ($path in $found) {
        try {
            # Drop whole-line // comments so Windows PowerShell 5.1 can read the file too.
            $text = (Get-Content $path -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*//' }) -join "`n"
            $json = $text | ConvertFrom-Json
        } catch {
            Write-Host "Could not read $path. Add this line under profiles.defaults yourself:" -ForegroundColor Yellow
            Write-Host "  `"experimental.pixelShaderPath`": `"$($shader.Replace('\', '\\'))`""
            continue
        }

        $backup = "$path.backup-$(Get-Date -Format yyyyMMdd-HHmmss)"
        Copy-Item $path $backup

        if (-not $json.profiles.defaults) {
            $json.profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([pscustomobject]@{}) -Force
        }
        $json.profiles.defaults | Add-Member -NotePropertyName 'experimental.pixelShaderPath' -NotePropertyValue $shader -Force

        # Ctrl+Alt+S turns the effect on and off, unless that key is already taken.
        $taken = @(@($json.keybindings) + @($json.actions) | Where-Object { $_.keys -eq 'ctrl+alt+s' })
        if (-not $taken) {
            $action = [pscustomobject]@{ command = 'toggleShaderEffects'; keys = 'ctrl+alt+s' }
            $json | Add-Member -NotePropertyName actions -NotePropertyValue @(@($json.actions | Where-Object { $_ }) + $action) -Force
        }

        $out = $json | ConvertTo-Json -Depth 32
        [IO.File]::WriteAllText($path, $out, (New-Object Text.UTF8Encoding $false))
        Write-Host "Updated $path (backup: $backup)" -ForegroundColor Green
    }
    Write-Host 'Done. Open a new tab. Ctrl+Alt+S turns the effect on or off.'
}
