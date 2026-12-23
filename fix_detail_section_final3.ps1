$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$lines = Get-Content $path

# Lines 651-707 (0-indexed 650-706) are duplicate content outside children:[]
# Remove lines 651-707 (0-indexed 650-706)
$newLines = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $lines.Length; $i++) {
    if ($i -ge 650 -and $i -le 706) {
        continue  # Skip lines 651-707
    }
    $newLines.Add($lines[$i])
}

Set-Content $path $newLines
Write-Output "Removed lines 651-707 (0-indexed 650-706)"
Write-Output "New line count: $($newLines.Count)"