import 'package:citecoach/core/widgets/liquid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../setup/domain/setup_state.dart';
import '../setup/providers/setup_provider.dart';

class OfflineSetup extends ConsumerStatefulWidget {
  const OfflineSetup({super.key});
  @override
  ConsumerState<OfflineSetup> createState() => _Setup();
}

class _Setup extends ConsumerState<OfflineSetup> {
  bool welcome = true, working = false;
  Future<void> next(SetupState state) async {
    if (working) return;
    setState(() => working = true);
    final notifier = ref.read(setupProvider.notifier);
    try {
      switch (state.currentStep) {
        case SetupStep.privacy:
          if (welcome) {
            setState(() => welcome = false);
            return;
          }
          await notifier.acceptPrivacy();
          break;
        case SetupStep.complete:
          await notifier.completeSetup();
          break;
        case SetupStep.downloading:
          if (state.isDownloading) {
            notifier.pauseDownload();
            return;
          }
          if (state.isPaused) {
            notifier.resumeDownload();
            return;
          }
          await notifier.retryDownload();
          break;
        default:
          await notifier.startDownload();
      }
      if (mounted) {
        final step = ref.read(setupProvider).currentStep;
        context.go(step == SetupStep.done ? '/home' : step.routePath);
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(setupProvider);
    final step = state.currentStep;
    final first = step == SetupStep.privacy && welcome;
    final downloading = step == SetupStep.downloading;
    final progress = (state.downloadProgress * 100).floor();
    final (icon, title, detail, cta) = switch (step) {
      SetupStep.privacy when first => (
          Icons.auto_awesome_rounded,
          'Your private AI assistant',
          'Ask everyday questions, scan notes and make practice tests.',
          'Get started'
        ),
      SetupStep.privacy => (
          Icons.verified_user_outlined,
          'Your privacy',
          'Thinkly reads your files on this device. Internet is needed for setup. Only share files with people and apps you trust.',
          'Continue'
        ),
      SetupStep.downloading => (
          Icons.download_rounded,
          state.hasError
              ? 'Download interrupted'
              : state.isDownloading
                  ? (progress >= 99
                      ? 'Verifying download…'
                      : 'Setting up Thinkly')
                  : 'Download paused',
          state.hasError
              ? 'Check your connection and available storage.'
              : 'Keep the app open until setup finishes.',
          state.hasError
              ? 'Try again'
              : state.isDownloading
                  ? 'Pause download'
                  : 'Resume download'
        ),
      SetupStep.complete => (
          Icons.check_circle_outline,
          'You’re ready!',
          'You can now use Thinkly without internet.',
          'Open Thinkly'
        ),
      _ => (
          Icons.download_rounded,
          'Set up offline access',
          'Download once in Thinkly to use AI without internet. Allow 2 GB of free space.',
          'Download for offline use'
        )
    };
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(26),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('✦ Thinkly',
                          style: theme.textTheme.headlineMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 44),
                      AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: Container(
                              key: ValueKey(title),
                              height: 170,
                              width: 170,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle, gradient: ocean),
                              child: downloading
                                  ? Stack(
                                      alignment: Alignment.center,
                                      children: [
                                          SizedBox.square(
                                              dimension: 160,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 10,
                                                  color:
                                                      const Color(0xffff796b),
                                                  value: state.downloadProgress
                                                      .clamp(0, 1)
                                                      .toDouble())),
                                          Text('$progress%',
                                              style: theme
                                                  .textTheme.headlineMedium
                                                  ?.copyWith(
                                                      color: Colors.white))
                                        ])
                                  : Icon(icon, size: 86, color: Colors.white))),
                      const SizedBox(height: 36),
                      Text(title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 18),
                      Text(detail,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge),
                      const SizedBox(height: 20),
                      if (step == SetupStep.modelSetup)
                        const Card(
                            child: ListTile(
                                leading: Icon(Icons.wifi),
                                title: Text('Wi-Fi recommended'),
                                subtitle: Text('About 1.2 GB to download'))),
                      const SizedBox(height: 36),
                      SizedBox(
                          width: double.infinity,
                          height: 58,
                          child: FilledButton(
                              onPressed: working ||
                                      (progress >= 99 && state.isDownloading)
                                  ? null
                                  : () => next(state),
                              child: Text(progress >= 99 && state.isDownloading
                                  ? "Checking files…"
                                  : cta))),
                      if (step == SetupStep.modelSetup || downloading)
                        TextButton(
                            onPressed: working
                                ? null
                                : () async {
                                    await ref
                                        .read(setupProvider.notifier)
                                        .skipDownload();
                                    if (context.mounted) context.go('/home');
                                  },
                            child:
                                const Text('Use scanning and maths without AI'))
                    ])))));
  }
}
