$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$content = Get-Content $path -Raw

# Fix 1: Replace '          ] else if (widget.section.type == 'steps' &&' 
# with '          ),' + newline + '          if (widget.section.type == 'steps' &&'
$old1 = "          ] else if (widget.section.type == 'steps' &&"
$new1 = "          )," + [Environment]::NewLine + "          if (widget.section.type == 'steps' &&"
$content = $content.Replace($old1, $new1)

# Fix 2: Replace '          ] else if (widget.section.type == 'table' &&'
# with '          ),' + newline + '          if (widget.section.type == 'table' &&'
$old2 = "          ] else if (widget.section.type == 'table' &&"
$new2 = "          )," + [Environment]::NewLine + "          if (widget.section.type == 'table' &&"
$content = $content.Replace($old2, $new2)

# Fix 3: Replace '          ] else if (widget.section.type == 'image') ...['
# with '          ],' + newline + '          if (widget.section.type == 'image') ...['
$old3 = "          ] else if (widget.section.type == 'image') ...["
$new3 = "          ]," + [Environment]::NewLine + "          if (widget.section.type == 'image') ...["
$content = $content.Replace($old3, $new3)

Set-Content $path $content
Write-Output "Done"