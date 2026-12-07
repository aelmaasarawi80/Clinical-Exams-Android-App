import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/rubric_exam.dart';
import '../theme/app_theme.dart';

/// Slider starting at maximum mark with discrete 0.25-mark steps and +/- fine controls.
class QuarterMarkSlider extends StatelessWidget {
  final String label;
  final double value;
  final double maxMark;
  final ValueChanged<double> onChanged;
  final Widget? trailingAction;
  final bool enabled;

  const QuarterMarkSlider({
    super.key,
    required this.label,
    required this.value,
    required this.maxMark,
    required this.onChanged,
    this.trailingAction,
    this.enabled = true,
  });

  Color _scoreColor() {
    if (value >= maxMark) return AppTheme.teal;
    if (value <= 0.0) return AppTheme.danger;
    if (value < maxMark * 0.5) return AppTheme.warning;
    return AppTheme.navy;
  }

  void _update(double next) {
    final snapped = snapToQuarter(next, maxMark);
    if ((snapped - value).abs() >= 0.001) {
      HapticFeedback.selectionClick();
      onChanged(snapped);
    }
  }

  String _formatMark(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    if ((v * 2) == (v * 2).roundToDouble()) return v.toStringAsFixed(1);
    return v.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final divisions = (maxMark * 4).round();
    final color = _scoreColor();

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: value < maxMark ? color.withOpacity(0.04) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: value < maxMark ? color.withOpacity(0.25) : AppTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              if (trailingAction != null) ...[
                trailingAction!,
                const SizedBox(width: 6),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_formatMark(value)} / ${_formatMark(maxMark)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              _StepButton(
                icon: Icons.remove,
                enabled: enabled && value > 0,
                onTap: () => _update(value - 0.25),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: color,
                    disabledActiveTrackColor: color.withOpacity(0.55),
                    inactiveTrackColor: AppTheme.border,
                    disabledInactiveTrackColor: AppTheme.border,
                    thumbColor: color,
                    disabledThumbColor: color.withOpacity(0.75),
                    overlayColor: color.withOpacity(0.14),
                    tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2.2),
                    activeTickMarkColor: Colors.white.withOpacity(0.85),
                    inactiveTickMarkColor: const Color(0xFF94A3B8),
                    trackHeight: 6,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
                  ),
                  child: Slider(
                    value: value.clamp(0.0, maxMark),
                    min: 0.0,
                    max: maxMark,
                    divisions: divisions > 0 ? divisions : 1,
                    label: _formatMark(value),
                    onChanged: enabled ? _update : null,
                  ),
                ),
              ),
              _StepButton(
                icon: Icons.add,
                enabled: enabled && value < maxMark,
                onTap: () => _update(value + 0.25),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _StepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 18,
            color: enabled ? AppTheme.navy : const Color(0xFFCBD5E1),
          ),
        ),
      ),
    );
  }
}
