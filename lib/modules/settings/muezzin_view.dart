import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/widgets/fitted_sheet.dart';
import '../../core/constants/muezzins.dart';
import '../../core/services/adhan_preview.dart';
import '../../core/services/adhan_sounds.dart';
import '../../core/services/notification_refresh.dart';
import '../../core/services/prayer_notification_service.dart';
import '../../core/services/voice_downloads.dart';
import '../../core/state/settings_cubit.dart';
import '../../core/state/settings_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/l10n_ext.dart';

/// Whose adhan the prayer alert plays: a bundled recording, or one the user
/// has on their phone (with a separate one for Fajr if they like).
class MuezzinView extends StatefulWidget {
  const MuezzinView({super.key});

  @override
  State<MuezzinView> createState() => _MuezzinViewState();
}

class _MuezzinViewState extends State<MuezzinView> {
  late final Future<bool> _canPickFile = AdhanSounds.canPickFile();

  @override
  void dispose() {
    AdhanPreview.stop();
    super.dispose();
  }

  Future<void> _preview(String key, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.adhanPreviewFailed;
    if (!await AdhanPreview.toggle(key, uri)) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  /// Asks where to choose from, then lets the user choose.
  Future<void> _choose({required bool fajr}) async {
    final cubit = context.read<SettingsCubit>();
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final canFile = await _canPickFile;
    if (!mounted) return;
    final fromFile = !canFile
        ? false
        : await showFittedSheet<bool>(
            context,
            builder: (context) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.audio_file_outlined),
                    title: Text(l10n.chooseAudioFile),
                    subtitle: Text(l10n.chooseAudioFileSubtitle),
                    onTap: () => Navigator.pop(context, true),
                  ),
                  ListTile(
                    leading: const Icon(Icons.library_music_outlined),
                    title: Text(l10n.choosePhoneSound),
                    subtitle: Text(l10n.choosePhoneSoundSubtitle),
                    onTap: () => Navigator.pop(context, false),
                  ),
                ],
              ),
            ),
          );
    if (fromFile == null) return;
    try {
      final current = fajr ? cubit.state.customFajrAdhan : cubit.state.customAdhan;
      final picked = fromFile ? await AdhanSounds.pickFile() : await AdhanSounds.pickSystem(current: current?.uri);
      if (picked == null) return;
      await cubit.setCustomAdhan(picked, fajr: fajr);
    } on PlatformException catch (e) {
      debugPrint('Adhan not chosen: $e');
      messenger.showSnackBar(SnackBar(content: Text(l10n.customAdhanFailed)));
    }
  }

  Future<void> _download(DownloadableVoice voice) async {
    final cubit = context.read<SettingsCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.voiceDownloadFailed;
    await AdhanPreview.stop();
    try {
      final saved = await VoiceDownloads.download(voice);
      await cubit.setDownloadedVoice(voice.id, saved);
    } catch (e) {
      debugPrint('Voice not downloaded: $e');
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _test(SettingsState state) async {
    final muezzin = await NotificationRefresh.playableMuezzin(state);
    if (!mounted) return;
    await PrayerNotificationService.showTest(
      locale: Localizations.localeOf(context),
      sound: state.prayerSound,
      muezzin: muezzin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.muezzinSetting)),
      body: BlocBuilder<SettingsCubit, SettingsState>(
        builder: (context, state) {
          final cubit = context.read<SettingsCubit>();
          final custom = state.customAdhan;
          final selected = state.muezzin.id;
          return RadioGroup<String>(
            groupValue: selected,
            onChanged: (id) {
              if (id != null) cubit.setMuezzin(id);
            },
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              children: [
                _Header(l10n.bundledAdhans),
                for (final m in Muezzins.all)
                  RadioListTile<String>(
                    value: m.id,
                    title: Text(
                      m == Muezzins.standard ? l10n.muezzinDefault : (context.isArabic ? m.nameAr : m.nameEn),
                    ),
                    secondary: AdhanSounds.supported
                        ? _PlayButton(
                            previewKey: m.id,
                            onPressed: () => _preview(m.id, AdhanPreview.bundledUri(m)),
                          )
                        : null,
                  ),
                if (AdhanSounds.supported) ...[
                  _Header(l10n.moreVoicesTitle),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                    child: Text(
                      l10n.moreVoicesIntro,
                      style: context.texts.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  FutureBuilder<bool>(
                    future: _canPickFile,
                    builder: (context, snap) => Column(
                      children: [
                        if (snap.data == false)
                          Padding(
                            padding: AppSpacing.pageH,
                            child: Text(l10n.voiceNeedsAndroid10, style: context.texts.bodySmall),
                          ),
                        for (final v in Muezzins.downloads)
                          _VoiceRow(
                            voice: v,
                            saved: state.downloadedVoices[v.id],
                            canDownload: snap.data ?? false,
                            onPreview: (key, uri) => _preview(key, uri),
                            onDownload: () => _download(v),
                            onRemove: () => cubit.setDownloadedVoice(v.id, null),
                          ),
                      ],
                    ),
                  ),
                ],
                _Header(l10n.customAdhanTitle),
                if (!AdhanSounds.supported)
                  Padding(
                    padding: AppSpacing.pageH,
                    child: Text(l10n.customAdhanAndroidOnly, style: context.texts.bodyMedium),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                    child: Text(
                      l10n.customAdhanIntro,
                      style: context.texts.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  if (custom == null)
                    Padding(
                      padding: AppSpacing.pageH,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.tonalIcon(
                          onPressed: () => _choose(fajr: false),
                          icon: const Icon(Icons.add),
                          label: Text(l10n.chooseRecording),
                        ),
                      ),
                    )
                  else ...[
                    RadioListTile<String>(
                      value: Muezzins.customId,
                      title: Text(custom.title.isEmpty ? l10n.customAdhanTitle : custom.title),
                      subtitle: Text(l10n.customAdhanFourPrayers),
                      secondary: _SoundActions(
                        previewKey: Muezzins.customId,
                        onPlay: () => _preview(Muezzins.customId, Uri.parse(custom.uri)),
                        onChange: () => _choose(fajr: false),
                        onRemove: () => cubit.setCustomAdhan(null),
                      ),
                    ),
                    ListTile(
                      contentPadding: const EdgeInsetsDirectional.only(start: 72, end: AppSpacing.lg),
                      title: Text(l10n.customFajrAdhan),
                      subtitle: Text(state.customFajrAdhan?.title ?? l10n.customFajrSame),
                      trailing: state.customFajrAdhan == null
                          ? TextButton(onPressed: () => _choose(fajr: true), child: Text(l10n.chooseRecordingShort))
                          : _SoundActions(
                              previewKey: 'custom-fajr',
                              onPlay: () => _preview('custom-fajr', Uri.parse(state.customFajrAdhan!.uri)),
                              onChange: () => _choose(fajr: true),
                              onRemove: () => cubit.setCustomAdhan(null, fajr: true),
                            ),
                    ),
                  ],
                ],
                const SizedBox(height: AppSpacing.lg),
                Padding(
                  padding: AppSpacing.pageH,
                  child: OutlinedButton.icon(
                    onPressed: state.prayerNotifications ? () => _test(state) : null,
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(l10n.testAdhan),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.sm),
    child: Text(
      text,
      style: context.texts.titleSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w700),
    ),
  );
}

/// Plays a few seconds of a voice, or stops it.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.previewKey, required this.onPressed});

  final String previewKey;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: AdhanPreview.playing,
    builder: (context, playing, _) {
      final on = playing == previewKey;
      return IconButton(
        key: Key('adhan-preview-$previewKey'),
        tooltip: on ? context.l10n.adhanPreviewStop : context.l10n.adhanPreviewPlay,
        icon: Icon(on ? Icons.stop_circle_outlined : Icons.play_circle_outline),
        onPressed: onPressed,
      );
    },
  );
}

/// Listen to, change or remove one of the user's recordings.
class _SoundActions extends StatelessWidget {
  const _SoundActions({
    required this.previewKey,
    required this.onPlay,
    required this.onChange,
    required this.onRemove,
  });

  final String previewKey;
  final VoidCallback onPlay;
  final VoidCallback onChange;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _PlayButton(previewKey: previewKey, onPressed: onPlay),
      IconButton(tooltip: context.l10n.changeRecording, icon: const Icon(Icons.edit_outlined), onPressed: onChange),
      IconButton(tooltip: context.l10n.removeRecording, icon: const Icon(Icons.delete_outline), onPressed: onRemove),
    ],
  );
}

/// A voice from [Muezzins.downloads]: its name, who made it and its licence,
/// a play button to hear it first, and Download, or a choice once it is
/// on the phone.
class _VoiceRow extends StatelessWidget {
  const _VoiceRow({
    required this.voice,
    required this.saved,
    required this.canDownload,
    required this.onPreview,
    required this.onDownload,
    required this.onRemove,
  });

  final DownloadableVoice voice;
  final SavedVoice? saved;
  final bool canDownload;
  final void Function(String key, Uri uri) onPreview;
  final VoidCallback onDownload;
  final VoidCallback onRemove;

  static Key downloadKey(String id) => Key('voice-download-$id');
  static Key removeKey(String id) => Key('voice-remove-$id');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final saved = this.saved;
    final name = context.isArabic ? voice.nameAr : voice.nameEn;
    final credit = l10n.voiceCredit(voice.author, voice.licence);
    final details = [
      credit,
      if (voice.fajrUrl != null) l10n.voiceHasFajr,
      if (saved == null) l10n.voiceSizeMb((voice.totalBytes / 1000000).toStringAsFixed(1)),
    ].join(' · ');
    final previewKey = 'voice-${voice.id}';
    final play = _PlayButton(
      previewKey: previewKey,
      onPressed: () => onPreview(previewKey, Uri.parse(saved?.uri ?? voice.url)),
    );
    if (saved != null) {
      return RadioListTile<String>(
        value: voice.id,
        title: Text(name),
        subtitle: Text(details),
        secondary: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            play,
            IconButton(
              key: removeKey(voice.id),
              tooltip: l10n.voiceRemove,
              icon: const Icon(Icons.delete_outline),
              onPressed: onRemove,
            ),
          ],
        ),
      );
    }
    return ValueListenableBuilder<Map<String, double>>(
      valueListenable: VoiceDownloads.progress,
      builder: (context, progress, _) {
        final p = progress[voice.id];
        return ListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: AppSpacing.lg, end: AppSpacing.sm),
          title: Text(name),
          subtitle: p == null
              ? Text(details)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.voiceDownloading),
                    const SizedBox(height: AppSpacing.xs),
                    LinearProgressIndicator(value: p),
                  ],
                ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              play,
              if (p == null)
                IconButton.filledTonal(
                  key: downloadKey(voice.id),
                  tooltip: l10n.voiceDownload,
                  icon: const Icon(Icons.download_outlined),
                  onPressed: canDownload ? onDownload : null,
                ),
            ],
          ),
        );
      },
    );
  }
}
