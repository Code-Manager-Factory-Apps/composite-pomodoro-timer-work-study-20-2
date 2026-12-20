import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/utils/download_trigger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Descriptor for a downloadable release artifact hosted alongside the Web app.
@immutable
class DownloadArtifact {
  const DownloadArtifact({
    required this.id,
    required this.platform,
    required this.filename,
    required this.relativePath,
    required this.description,
    required this.icon,
    this.isPrimary = false,
  });

  final String id;
  final String platform;
  final String filename;
  final String relativePath;
  final String description;
  final IconData icon;
  final bool isPrimary;
}

/// Official release artifacts served from the hosted `downloads/` directory.
const List<DownloadArtifact> kReleaseDownloads = [
  DownloadArtifact(
    id: 'android_apk',
    platform: 'Android (Installable APK)',
    filename: 'composite-pomodoro-timer-android.apk',
    relativePath: 'downloads/composite-pomodoro-timer-android.apk',
    description:
        'Full phone-clock background timing, ongoing notification & loud alarm bell.',
    icon: Icons.android_rounded,
    isPrimary: true,
  ),
  DownloadArtifact(
    id: 'linux',
    platform: 'Linux Desktop',
    filename: 'composite-pomodoro-timer-linux.tar.gz',
    relativePath: 'downloads/composite-pomodoro-timer-linux.tar.gz',
    description: 'Native x64 bundle with desktop notifications & bell audio.',
    icon: Icons.laptop_rounded,
  ),
  DownloadArtifact(
    id: 'windows',
    platform: 'Windows Desktop',
    filename: 'composite-pomodoro-timer-windows.zip',
    relativePath: 'downloads/composite-pomodoro-timer-windows.zip',
    description: 'Portable Windows archive with toast notifications & bell audio.',
    icon: Icons.desktop_windows_rounded,
  ),
  DownloadArtifact(
    id: 'macos',
    platform: 'macOS Desktop',
    filename: 'composite-pomodoro-timer-macos.zip',
    relativePath: 'downloads/composite-pomodoro-timer-macos.zip',
    description: 'Universal macOS app bundle with native notifications & bell audio.',
    icon: Icons.laptop_mac_rounded,
  ),
];

/// Presents the [DownloadsDialog] from any screen.
Future<void> showDownloadsDialog(
  BuildContext context, {
  void Function(DownloadArtifact artifact)? onDownload,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => DownloadsDialog(onDownload: onDownload),
  );
}

/// Clean Downloads & Install dialog linking directly to the Android APK
/// (`downloads/composite-pomodoro-timer-android.apk`) and Desktop release builds.
class DownloadsDialog extends StatelessWidget {
  const DownloadsDialog({
    super.key,
    this.onDownload,
  });

  final void Function(DownloadArtifact artifact)? onDownload;

  void _handleArtifactTap(BuildContext context, DownloadArtifact artifact) {
    if (onDownload != null) {
      onDownload!(artifact);
      return;
    }

    final triggered =
        triggerBrowserDownload(artifact.relativePath, artifact.filename);
    if (!triggered) {
      Clipboard.setData(ClipboardData(text: artifact.relativePath));
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          triggered
              ? 'Downloading ${artifact.filename}...'
              : 'Copied artifact path: ${artifact.relativePath}',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final theme = Theme.of(context);
    final primaryArtifact = kReleaseDownloads.first;
    final desktopArtifacts = kReleaseDownloads.skip(1).toList(growable: false);

    return Dialog(
      key: const Key('downloads_dialog'),
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: palette.softTint(palette.workAccent),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.download_for_offline_outlined,
                      color: palette.workAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Download & Install',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '100% offline, local-only builds · No accounts',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('downloads_close_button'),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Primary Android APK card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.softTint(palette.studyAccent, alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: palette.studyAccent.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          primaryArtifact.icon,
                          color: palette.studyAccent,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            primaryArtifact.platform,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: palette.studyAccent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Recommended',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      primaryArtifact.description,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      primaryArtifact.relativePath,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('download_android_apk'),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.studyAccent,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () =>
                            _handleArtifactTap(context, primaryArtifact),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text(
                          kIsWeb ? 'Download Android APK' : 'Get Android APK',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'On Android, open the downloaded APK and allow "Install unknown apps" if prompted.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Desktop Builds',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: palette.inkSecondary,
                ),
              ),
              const SizedBox(height: 10),
              for (final artifact in desktopArtifacts) ...[
                _DesktopDownloadRow(
                  artifact: artifact,
                  onTap: () => _handleArtifactTap(context, artifact),
                ),
                if (artifact != desktopArtifacts.last)
                  const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopDownloadRow extends StatelessWidget {
  const _DesktopDownloadRow({
    required this.artifact,
    required this.onTap,
  });

  final DownloadArtifact artifact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(artifact.icon, color: palette.inkPrimary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(artifact.platform, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  artifact.relativePath,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            key: Key('download_${artifact.id}'),
            onPressed: onTap,
            icon: const Icon(
              kIsWeb ? Icons.download_rounded : Icons.content_copy_rounded,
              size: 16,
            ),
            label: const Text(kIsWeb ? 'Download' : 'Get'),
          ),
        ],
      ),
    );
  }
}
