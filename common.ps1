# Shared helpers for notify.ps1 and popup.ps1.
# config.json holds the defaults; config.local.json (not in git) overrides any top-level key,
# so you can keep your own language/theme without touching the tracked file.

function Get-NotifierConfig([string]$root) {
    $cfg = Get-Content (Join-Path $root 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $localFile = Join-Path $root 'config.local.json'
    if (Test-Path $localFile) {
        $local = Get-Content $localFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($prop in $local.PSObject.Properties) {
            if ($cfg.PSObject.Properties[$prop.Name]) { $cfg.($prop.Name) = $prop.Value }
            else { $cfg | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value }
        }
    }
    return $cfg
}

# Text for the chosen language (lang\<code>.json), falling back to English.
function Get-NotifierText([string]$root, $cfg) {
    $code = [string]$cfg.language
    if (-not $code) { $code = 'en' }
    $file = Join-Path $root "lang\$code.json"
    if (-not (Test-Path $file)) { $file = Join-Path $root 'lang\en.json' }
    return (Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json)
}
