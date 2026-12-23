$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$lines = Get-Content $path
$newLines = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $lines.Length; $i++) {
    # Remove line 720 (index 719) which has extra )
    # and line 721 (index 720) which has extra )
    if ($i -eq 719 -or $i -eq 720) {
        continue
    }
    $newLines.Add($lines[$i])
}
Set-Content $path $newLines
Write-Output "Removed extra ) from lines 720-721"