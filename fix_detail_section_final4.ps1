$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$lines = Get-Content $path

# Find _DetailImageSection.build() and replace it with clean code
# Looking for the pattern: class _DetailImageSection ... { ... build(BuildContext context) { ... }
# Find start line
$startIdx = -1
$endIdx = -1
for ($i = 0; $i -lt $lines.Length; $i++) {
    if ($lines[$i] -match 'class _DetailImageSection extends StatelessWidget') {
        $startIdx = $i
    }
    if ($startIdx -ge 0 -and $lines[$i] -match '^\}$') {
        # This is the closing brace of _DetailImageSection class
        $endIdx = $i
        break
    }
}

if ($startIdx -eq -1 -or $endIdx -eq -1) {
    Write-Output "Could not find _DetailImageSection class"
    exit 1
}

Write-Output "Found _DetailImageSection at lines $($startIdx+1)-$($endIdx+1)"

# New _DetailImageSection.build() code
$newBuild = @'
  @override
  Widget build(BuildContext context) {
    final imagePath = section.image;
    if (imagePath == null || imagePath.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _showImageDialog(context, imagePath, section.caption),
          child: Image.asset(
            imagePath,
            height: 160,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Container(
              height: 160,
              color: AppColors.surfaceHighest,
              child: const Center(
                child: Icon(
                  Icons.broken_image_rounded,
                  color: AppColors.textFaint,
                  size: 32,
                ),
              ),
            ),
          ),
        ),
        if (section.caption != null) ...[
          const SizedBox(height: 8),
          Text(
            section.caption!,
            style: const TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 12,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }

  void _showImageDialog(BuildContext context, String imagePath, String? caption) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  imagePath,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Container(
                    color: AppColors.surfaceHighest,
                    child: const Center(
                      child: Icon(
                        Icons.broken_image_rounded,
                        color: AppColors.textFaint,
                        size: 48,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (caption != null)
              Text(
                caption,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontSize: 13,
                  color: AppColors.textMuted,
                  height: 1.4,
                ),
              ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

'@

# Replace lines $startIdx+1 to $endIdx (0-indexed) with newBuild
$newLines = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $startIdx; $i++) {
    $newLines.Add($lines[$i])
}
$newLines.Add($newBuild)
for ($i = ($endIdx + 1); $i -lt $lines.Length; $i++) {
    $newLines.Add($lines[$i])
}

Set-Content $path $newLines
Write-Output "Replaced _DetailImageSection.build()"