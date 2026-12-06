import 'package:material_ui/material_ui.dart';

import '../../../data/models/reader_settings.dart';
import '../reader_style.dart';
import '../settings_controller.dart';

Future<void> showReaderSettingsSheet(
  BuildContext context,
  SettingsController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ReaderSettingsSheet(controller: controller),
  );
}

class _ReaderSettingsSheet extends StatelessWidget {
  const _ReaderSettingsSheet({required this.controller});

  final SettingsController controller;

  Future<void> _saveSettings(
    BuildContext context,
    ReaderSettings settings,
  ) async {
    try {
      await controller.update(settings);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save reading settings: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.settings;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Reading settings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 20),
              const _SectionLabel('Theme'),
              Row(
                children: [
                  for (final mode in ReaderThemeMode.values)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: mode == ReaderThemeMode.values.last ? 0 : 10,
                        ),
                        child: _ThemeChip(
                          mode: mode,
                          selected: settings.theme == mode,
                          onTap: () => _saveSettings(
                            context,
                            settings.copyWith(theme: mode),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const _SectionLabel('Font'),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ReaderFont>(
                  showSelectedIcon: false,
                  segments: [
                    for (final font in ReaderFont.values)
                      ButtonSegment(
                        value: font,
                        label: Text(
                          font.label,
                          style: TextStyle(fontFamily: font.family),
                        ),
                      ),
                  ],
                  selected: {settings.font},
                  onSelectionChanged: (value) => _saveSettings(
                    context,
                    settings.copyWith(font: value.first),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const _SectionLabel('Alignment'),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ReaderAlignment>(
                  showSelectedIcon: false,
                  segments: [
                    for (final alignment in ReaderAlignment.values)
                      ButtonSegment(
                        value: alignment,
                        icon: Icon(alignment.icon),
                        label: Text(alignment.label),
                      ),
                  ],
                  selected: {settings.alignment},
                  onSelectionChanged: (value) => _saveSettings(
                    context,
                    settings.copyWith(alignment: value.first),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _StepperRow(
                label: 'Text size',
                value: settings.fontSize.round().toString(),
                onDecrease: settings.fontSize > ReaderSettings.minFontSize
                    ? () => _saveSettings(
                        context,
                        settings.copyWith(
                          fontSize:
                              settings.fontSize - ReaderSettings.fontSizeStep,
                        ),
                      )
                    : null,
                onIncrease: settings.fontSize < ReaderSettings.maxFontSize
                    ? () => _saveSettings(
                        context,
                        settings.copyWith(
                          fontSize:
                              settings.fontSize + ReaderSettings.fontSizeStep,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              _StepperRow(
                label: 'Line height',
                value: settings.lineHeight.toStringAsFixed(1),
                onDecrease: settings.lineHeight > ReaderSettings.minLineHeight
                    ? () => _saveSettings(
                        context,
                        settings.copyWith(
                          lineHeight:
                              settings.lineHeight -
                              ReaderSettings.lineHeightStep,
                        ),
                      )
                    : null,
                onIncrease: settings.lineHeight < ReaderSettings.maxLineHeight
                    ? () => _saveSettings(
                        context,
                        settings.copyWith(
                          lineHeight:
                              settings.lineHeight +
                              ReaderSettings.lineHeightStep,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: settings.isDefault
                      ? null
                      : () => _saveSettings(context, ReaderSettings.defaults),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Reset to default'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.outline),
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final ReaderThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderPalette.of(mode);
    final primary = Theme.of(context).colorScheme.primary;

    return Semantics(
      button: true,
      selected: selected,
      label: '${mode.label} theme',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? primary : palette.divider,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Aa',
                style: TextStyle(
                  color: palette.text,
                  fontSize: 22,
                  fontFamily: 'serif',
                ),
              ),
              Text(
                mode.label,
                style: TextStyle(color: palette.secondaryText, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final String value;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
        ),
        IconButton.filledTonal(
          tooltip: 'Decrease ${label.toLowerCase()}',
          onPressed: onDecrease,
          icon: const Icon(Icons.remove_rounded),
        ),
        SizedBox(
          width: 56,
          child: Center(
            child: Text(value, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Increase ${label.toLowerCase()}',
          onPressed: onIncrease,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }
}
