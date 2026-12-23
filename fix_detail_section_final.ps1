$path = 'C:\Users\Muhammad Zikry\Desktop\AR/lib/screens/part_detail_screen.dart'
$lines = Get-Content $path

# Find start and end of _DetailSectionState.build() expanded state (lines 474-711, 0-indexed 473-710)
# And _DetailImageSection.build() (lines 721-723, 0-indexed 720-722)

$newBuild = @'
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Header with collapse toggle ----
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  widget.section.heading,
                  style: const TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    height: 1.2,
                  ),
                ),
              ),
              GestureDetector(
                onTap: widget.onToggle,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.expand_less_rounded,
                    size: 16,
                    color: AppColors.mint,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ---- Content by type ----
          if (widget.section.type == 'bullets' &&
              widget.section.items != null) ...[
            for (final item in widget.section.items!) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: AppColors.mint,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 13,
                          color: AppColors.text,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (widget.section.type == 'steps' &&
              widget.section.items != null) ...[
            for (var i = 0; i < widget.section.items!.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.mint.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.mint.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.mint,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.section.items![i],
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 13,
                          color: AppColors.text,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (widget.section.type == 'table' &&
              widget.section.columns != null &&
              widget.section.rows != null) ...[
            _DetailTable(
              columns: widget.section.columns!,
              rows: widget.section.rows!,
            ),
          ],
          if (widget.section.type == 'image') ...[
            _DetailImageSection(section: widget.section),
          ],
        ],
      ),
    );
  }
}

'@

# Replace lines 474-710 (0-indexed 473-709)
$newLines = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt 473; $i++) {
    $newLines.Add($lines[$i])
}
$newLines.Add($newBuild)
for ($i = 710; $i -lt $lines.Length; $i++) {
    $newLines.Add($lines[$i])
}

Set-Content $path $newLines
Write-Output "Replaced lines 474-710"