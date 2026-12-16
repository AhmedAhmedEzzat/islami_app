import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/reader_prefs.dart';
import '../../../../core/state/settings_cubit.dart';
import '../../../../core/state/settings_state.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/l10n_ext.dart';

/// The reader's "Aa" sheet: paper colour, page brightness, night paper
/// after Isha and the text size, all changed without leaving the page.
class ReadingSheet extends StatelessWidget {
  const ReadingSheet({super.key, required this.cubit, this.onShowGuide});

  final SettingsCubit cubit;

  /// Opens the guide to reading the tafsir.
  final VoidCallback? onShowGuide;

  static const Key guideKey = Key('reading-guide');

  static const Key nightAfterIshaKey = Key('reading-night-after-isha');
  static const Key brightnessKey = Key('reading-brightness');
  static const Key textSizeKey = Key('reading-text-size');
  static const Key textTafsirKey = Key('reading-text-tafsir');
  static Key paperKey(MushafPaper p) => Key('reading-paper-${p.name}');

  /// The swatch shown for each paper; "auto" shows half cream, half night.
  static const Map<MushafPaper, (Color, Color)> _swatches = {
    MushafPaper.auto: (Color(0xFFFFFBF0), Color(0xFF1F1B14)),
    MushafPaper.cream: (Color(0xFFFFFBF0), Color(0xFF1F1B14)),
    MushafPaper.white: (Color(0xFFFFFFFF), Color(0xFF141414)),
    MushafPaper.sepia: (Color(0xFFF3E7CF), Color(0xFF3A2E1F)),
    MushafPaper.night: (Color(0xFF1C1B17), Color(0xFFEDE6D3)),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<SettingsCubit, SettingsState>(
      bloc: cubit,
      buildWhen: (a, b) =>
          a.mushafPaper != b.mushafPaper ||
          a.quranFontScale != b.quranFontScale ||
          a.mushafView != b.mushafView,
      builder: (context, state) => ValueListenableBuilder<int>(
        valueListenable: ReaderPrefs.changes,
        builder: (context, _, _) {
          // The page view is sized by pinching the page itself; the slider
          // is for the text view.
          final mushaf = state.mushafView;
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.readingSheetTitle,
                    style: context.texts.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    l10n.paperColour,
                    style: context.texts.labelLarge?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      for (final p in MushafPaper.values) ...[
                        if (p != MushafPaper.values.first)
                          const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _Swatch(
                            key: paperKey(p),
                            colors: _swatches[p]!,
                            half: p == MushafPaper.auto,
                            label: _paperName(context, p),
                            selected: state.mushafPaper == p,
                            onTap: () => cubit.setMushafPaper(p),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    l10n.pageBrightness,
                    style: context.texts.labelLarge?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.brightness_low, size: 20),
                      Expanded(
                        child: Slider(
                          key: brightnessKey,
                          value: ReaderPrefs.brightness,
                          min: ReaderPrefs.minBrightness,
                          onChanged: ReaderPrefs.setBrightness,
                        ),
                      ),
                      const Icon(Icons.brightness_high, size: 20),
                    ],
                  ),
                  SwitchListTile(
                    key: nightAfterIshaKey,
                    contentPadding: EdgeInsets.zero,
                    value: ReaderPrefs.autoNight,
                    title: Text(l10n.nightAfterIsha),
                    subtitle: Text(l10n.nightAfterIshaHint),
                    onChanged: ReaderPrefs.setAutoNight,
                  ),
                  const Divider(),
                  Text(
                    l10n.quranTextSize,
                    style: context.texts.labelLarge?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (mushaf)
                    Text(
                      l10n.mushafTextSizeHint,
                      style: context.texts.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    )
                  else ...[
                    _SizeSlider(
                      key: textSizeKey,
                      value: state.quranFontScale.clamp(
                        SettingsState.minFontScale,
                        SettingsState.maxFontScale,
                      ),
                      onDone: cubit.setQuranFontScale,
                    ),
                    SwitchListTile(
                      key: textTafsirKey,
                      contentPadding: EdgeInsets.zero,
                      value: ReaderPrefs.textTafsir,
                      title: Text(l10n.textTafsirSetting),
                      subtitle: Text(l10n.textTafsirHint),
                      onChanged: ReaderPrefs.setTextTafsir,
                    ),
                  ],
                  if (onShowGuide != null)
                    ListTile(
                      key: guideKey,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.help_outline),
                      title: Text(l10n.readerGuideMenu),
                      onTap: onShowGuide,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static String _paperName(BuildContext context, MushafPaper p) => switch (p) {
    MushafPaper.auto => context.l10n.paperAutoShort,
    MushafPaper.cream => context.l10n.paperCream,
    MushafPaper.white => context.l10n.paperWhite,
    MushafPaper.sepia => context.l10n.paperSepiaShort,
    MushafPaper.night => context.l10n.paperNight,
  };
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.colors,
    required this.half,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final (Color, Color) colors;
  final bool half;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (paper, ink) = colors;
    final scheme = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Column(
          children: [
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: paper,
                gradient: half
                    ? const LinearGradient(
                        colors: [Color(0xFFFFFBF0), Color(0xFF1C1B17)],
                        stops: [0.5, 0.5],
                      )
                    : null,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 2.5 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: half
                  ? null
                  : Text(
                      'ب',
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 18,
                        color: ink,
                        height: 1,
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ExcludeSemantics(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelSmall?.copyWith(
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The text size slider. The size is kept when the finger lifts, so the
/// page is not laid out again at every step on the way.
class _SizeSlider extends StatefulWidget {
  const _SizeSlider({super.key, required this.value, required this.onDone});

  final double value;
  final ValueChanged<double> onDone;

  @override
  State<_SizeSlider> createState() => _SizeSliderState();
}

class _SizeSliderState extends State<_SizeSlider> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final value = _dragging ?? widget.value;
    const min = SettingsState.minFontScale;
    const max = SettingsState.maxFontScale;
    return Row(
      children: [
        const Icon(Icons.text_decrease),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: ((max - min) * 10).round(),
            label: '${(value * 100).round()}%',
            onChanged: (v) => setState(() => _dragging = v),
            onChangeEnd: (v) {
              setState(() => _dragging = null);
              widget.onDone(v);
            },
          ),
        ),
        const Icon(Icons.text_increase),
      ],
    );
  }
}
