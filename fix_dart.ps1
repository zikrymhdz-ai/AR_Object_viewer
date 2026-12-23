$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$content = Get-Content $path -Raw

# Replace ] else if with ), followed by if on next line
$old1 = "          ] else if (widget.section.type == 'steps' &&"
$new1 = "          )," + [Environment]::NewLine + "          if (widget.section.type == 'steps' &&"
$content = $content.Replace($old1, $new1)

$old2 = "          ] else if (widget.section.type == 'table' &&"
$new2 = "          )," + [Environment]::NewLine + "          if (widget.section.type == 'table' &&"
$content = $content.Replace($old2, $new2)

$old3 = "          ] else if (widget.section.type == 'image') ...["
$new3 = "          ]," + [Environment]::NewLine + "          if (widget.section.type == 'image') ...["
$content = $content.Replace($old3, $new3)

Set-Content $path $content
Write-Output "Done"