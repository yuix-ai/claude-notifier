# Test popup tanpa Claude. Contoh:
#   .\test.ps1            -> dua-dua popup
#   .\test.ps1 input      -> popup perlu input sahaja
#   .\test.ps1 done       -> popup siap sahaja
param([ValidateSet('both','input','done')][string]$Which = 'both')
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$n = Join-Path $root 'notify.ps1'
if ($Which -in 'both','input') { & $n -Type input -Project 'test' -Message 'Claude nak guna Bash: npm install. Approve ke tidak?' }
if ($Which -eq 'both') { Start-Sleep -Milliseconds 900 }
if ($Which -in 'both','done') { & $n -Type done -Project 'test' -Message 'Render siap, fail ada dalam folder Final.' }
