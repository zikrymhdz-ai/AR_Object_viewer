$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$content = Get-Content $path -Raw

# Remove extra '],' and '),' between the bullets section and the next if block
# Line 604: '          ],'
# Line 605:           ),'
$old1 = "            ],\n          ],\n          ),\n          if (widget.section.type == 'table' &&"
$new1 = "            ],\n          if (widget.section.type == 'table' &&"
$content = $content.Replace($old1, $new1)

Set-Content $path $content
Write-Output "Done"