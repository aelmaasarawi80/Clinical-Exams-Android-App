import 'package:flutter/material.dart';

import '../../models/rubric_exam.dart';
import '../theme/app_theme.dart';

/// Interactive 1-4 canal bar with score badges, + Add Canal, remove, and canal label picker.
class CanalSelectorBar extends StatelessWidget {
  final int canalCount;
  final int selectedIndex;
  final List<String> canalLabels;
  final List<double> canalScores;
  final double canalMax;
  final ValueChanged<int> onSelectCanal;
  final VoidCallback onAddCanal;
  final VoidCallback? onRemoveLastCanal;
  final Future<void> Function(int canalIndex) onRenameCanal;
  final bool enabled;

  const CanalSelectorBar({
    super.key,
    required this.canalCount,
    required this.selectedIndex,
    required this.canalLabels,
    required this.canalScores,
    required this.canalMax,
    required this.onSelectCanal,
    required this.onAddCanal,
    this.onRemoveLastCanal,
    required this.onRenameCanal,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (int i = 0; i < canalCount; i++)
              _CanalPill(
                label: canalLabels[i],
                scoreText: '${canalScores[i].toStringAsFixed(2)}/${canalMax.toStringAsFixed(0)}',
                selected: i == selectedIndex,
                onTap: () => onSelectCanal(i),
                onRename: enabled ? () => onRenameCanal(i) : null,
              ),
            if (enabled && canalCount < 4)
              ActionChip(
                avatar: const Icon(Icons.add, size: 17, color: AppTheme.navy),
                label: const Text('Add Canal'),
                backgroundColor: const Color(0xFFEFF6FF),
                side: const BorderSide(color: Color(0xFFBFDBFE)),
                onPressed: onAddCanal,
              ),
            if (enabled && canalCount > 1 && onRemoveLastCanal != null)
              IconButton(
                tooltip: 'Remove last canal',
                icon: const Icon(Icons.remove_circle_outline, color: AppTheme.danger, size: 22),
                onPressed: onRemoveLastCanal,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          !enabled
              ? (canalCount == 1
                  ? 'Single canal recorded (read-only)'
                  : 'Averaging across $canalCount canals • Tap a canal chip to inspect its marks')
              : (canalCount == 1
                  ? 'Single canal active • Tap edit icon on canal chip to label (e.g. MB, P, D)'
                  : 'Averaging across $canalCount canals • Tap a canal chip to grade or edit its label'),
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
      ],
    );
  }
}

class _CanalPill extends StatelessWidget {
  final String label;
  final String scoreText;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRename;

  const _CanalPill({
    required this.label,
    required this.scoreText,
    required this.selected,
    required this.onTap,
    this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.navy : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppTheme.navy : AppTheme.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: selected ? Colors.white : AppTheme.navy,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withOpacity(0.18)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  scoreText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
              ),
              if (onRename != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: onRename,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.edit,
                      size: 14,
                      color: selected ? Colors.white70 : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> showCanalLabelDialog(
  BuildContext context, {
  required int canalIndex,
  required String currentLabel,
}) {
  final controller = TextEditingController(text: currentLabel);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Label Canal ${canalIndex + 1}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Canal Name',
              hintText: 'e.g. MB, ML, DB, P, D',
            ),
            textCapitalization: TextCapitalization.characters,
          ),
          const SizedBox(height: 12),
          const Text(
            'Quick presets:',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: RubricDefinitions.commonCanalLabels
                .map(
                  (preset) => ActionChip(
                    label: Text(preset),
                    onPressed: () => controller.text = preset,
                  ),
                )
                .toList(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final text = controller.text.trim();
            Navigator.pop(ctx, text.isEmpty ? 'Canal ${canalIndex + 1}' : text);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
