# Test the popups without Claude. Examples:
#   .\test.ps1            -> both popups
#   .\test.ps1 input      -> needs-input popup only
#   .\test.ps1 done       -> done popup only
param([ValidateSet('both','input','done')][string]$Which = 'both')
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$n = Join-Path $root 'notify.ps1'
if ($Which -in 'both','input') { & $n -Type input -Project 'test' -Message 'Claude wants to run Bash: npm install. Allow it?' }
if ($Which -eq 'both') { Start-Sleep -Milliseconds 900 }
if ($Which -in 'both','done') { & $n -Type done -Project 'test' -Message 'Render finished, the file is in the Final folder.' }
