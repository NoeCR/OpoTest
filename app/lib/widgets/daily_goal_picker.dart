import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/test_preferences.dart';
import '../theme/app_theme.dart';

/// Selector de cupo diario: presets y valor personalizado (1–500).
class DailyGoalPicker extends StatefulWidget {
  const DailyGoalPicker({
    super.key,
    required this.dailyGoal,
    required this.onDailyGoalChanged,
  });

  final int dailyGoal;
  final ValueChanged<int> onDailyGoalChanged;

  @override
  State<DailyGoalPicker> createState() => _DailyGoalPickerState();
}

class _DailyGoalPickerState extends State<DailyGoalPicker> {
  static const _customToken = -1;

  late final TextEditingController _customController;
  late bool _customMode;
  String? _customError;

  @override
  void initState() {
    super.initState();
    _customMode = !TestPreferences.isPresetDailyGoal(widget.dailyGoal);
    _customController = TextEditingController(
      text: _customMode ? '${widget.dailyGoal}' : '',
    );
  }

  @override
  void didUpdateWidget(covariant DailyGoalPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dailyGoal != widget.dailyGoal) {
      final preset = TestPreferences.isPresetDailyGoal(widget.dailyGoal);
      if (preset) {
        _customMode = false;
        _customError = null;
      } else {
        _customMode = true;
        final text = '${widget.dailyGoal}';
        if (_customController.text != text) {
          _customController.text = text;
        }
      }
    }
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _selectPreset(int value) {
    setState(() {
      _customMode = false;
      _customError = null;
    });
    widget.onDailyGoalChanged(value);
  }

  void _selectCustom() {
    setState(() {
      _customMode = true;
      _customError = null;
      if (_customController.text.isEmpty) {
        final seed = TestPreferences.isPresetDailyGoal(widget.dailyGoal)
            ? 100
            : widget.dailyGoal;
        _customController.text = '$seed';
        widget.onDailyGoalChanged(seed);
      }
    });
  }

  void _commitCustom(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) {
      setState(() {
        _customError = 'Indica un número entre ${TestPreferences.dailyGoalMin} y ${TestPreferences.dailyGoalMax}';
      });
      return;
    }
    final clamped = TestPreferences.clampDailyGoal(parsed);
    if (clamped != parsed) {
      setState(() {
        _customError =
            'El máximo es ${TestPreferences.dailyGoalMax} preguntas al día';
        _customController.text = '$clamped';
      });
    } else {
      setState(() => _customError = null);
    }
    if (clamped != widget.dailyGoal) {
      widget.onDailyGoalChanged(clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final presetSelected = TestPreferences.isPresetDailyGoal(widget.dailyGoal) && !_customMode;
    final options = [
      ...TestPreferences.dailyGoalOptions,
      _customToken,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((opt) {
            final isCustomChip = opt == _customToken;
            final on = isCustomChip ? _customMode : (presetSelected && opt == widget.dailyGoal);
            final label = isCustomChip ? 'Personalizado' : '$opt';
            return FilterChip(
              label: Text(label),
              selected: on,
              onSelected: (_) {
                if (isCustomChip) {
                  _selectCustom();
                } else {
                  _selectPreset(opt);
                }
              },
              selectedColor: AppTheme.primary.withValues(alpha: 0.15),
              checkmarkColor: AppTheme.primary,
              labelStyle: TextStyle(
                color: on ? AppTheme.primary : Colors.black87,
                fontWeight: on ? FontWeight.w600 : FontWeight.normal,
                fontSize: 13,
              ),
              side: BorderSide(color: on ? AppTheme.primary : Colors.black12),
            );
          }).toList(),
        ),
        if (_customMode) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _customController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Preguntas al día',
              hintText: '${TestPreferences.dailyGoalMin}–${TestPreferences.dailyGoalMax}',
              errorText: _customError,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: _commitCustom,
            onEditingComplete: () => _commitCustom(_customController.text),
          ),
        ],
      ],
    );
  }
}