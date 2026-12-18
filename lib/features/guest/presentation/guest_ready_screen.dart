import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/router/app_router.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../app/providers/studio_providers.dart';
import '../../../shared/widgets/studio_button.dart';
import '../../../shared/widgets/studio_card.dart';
import '../../events/application/event_controller.dart';

Color _guestPaletteSoft(Future<Map<String, String>> branding, BuildContext context) => AppColors.mutedOliveSoft;

class GuestReadyScreen extends ConsumerWidget {
  const GuestReadyScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(eventControllerProvider).activeEvent;
    final theme = Theme.of(context);
    if (event == null) {
      return Scaffold(backgroundColor: AppColors.ivoryBackground, body: Center(child: StudioCard(child: Column(
        mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.event_busy_outlined, size: 42),
          const SizedBox(height: AppSpacing.md),
          const Text('This experience is not available right now.'),
          const SizedBox(height: AppSpacing.md),
          StudioButton(label: 'Back to Welcome', onPressed: () => context.go(AppRoutes.welcome)),
        ],
      ))));
    }
    final settings = event.settings;
    final brandingFuture = ref.read(mediaStorageServiceProvider).readGuestBranding(event.id);
    final steps = <(IconData, String, String)>[
      (Icons.face_retouching_natural_outlined, 'Get into position', 'Stand comfortably in front of the camera and look towards the lens.'),
      (Icons.timer_outlined, 'Follow the countdown', 'The booth will count down before each photo. Get your pose ready.'),
      (Icons.auto_awesome_outlined, 'Have fun with every shot', 'You will take ${settings.photosPerSession} photos in this session.'),
      (Icons.check_circle_outline, 'Review your result', 'Your finished photo layout will be prepared when all shots are captured.'),
    ];
    return Scaffold(
      backgroundColor: AppColors.ivoryBackground,
      appBar: AppBar(backgroundColor: AppColors.ivoryBackground, title: Text(event.name),
        leading: IconButton(tooltip: 'Back', onPressed: () => context.go(AppRoutes.welcome), icon: const Icon(Icons.arrow_back))),
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FutureBuilder<Map<String, String>>(
              future: brandingFuture,
              builder: (context, snapshot) {
                final branding = snapshot.data ?? const <String, String>{};
                final logoPath = branding['logoPath'];
                return Column(children: [
                  if (logoPath != null && logoPath.isNotEmpty)
                    FutureBuilder<File>(
                      future: ref.read(mediaStorageServiceProvider).resolveScopedFile(eventId: event.id, relativePath: logoPath),
                      builder: (context, fileSnapshot) => fileSnapshot.hasData && fileSnapshot.data!.existsSync()
                          ? Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: Image.file(fileSnapshot.data!, height: 84, fit: BoxFit.contain))
                          : const SizedBox.shrink(),
                    ),
                  Text(branding['readyTitle']?.isNotEmpty == true ? branding['readyTitle']! : 'Ready for your close-up?', style: theme.textTheme.displaySmall, textAlign: TextAlign.center),
                  if (branding['readySubtitle']?.isNotEmpty == true) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(branding['readySubtitle']!, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                  ],
                ]);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            FutureBuilder<Map<String, String>>(
              future: brandingFuture,
              builder: (context, snapshot) {
                final text = snapshot.data?['instructionIntro'];
                return Text(text?.isNotEmpty == true ? text! : 'Here is how your photo experience will work.', style: theme.textTheme.titleMedium?.copyWith(color: AppColors.charcoalSecondary), textAlign: TextAlign.center);
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            for (var i = 0; i < steps.length; i++) ...[
              StudioCard(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 48, height: 48, decoration: BoxDecoration(
                  color: _guestPaletteSoft(brandingFuture, context), borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
                  child: Icon(steps[i].$1, color: AppColors.mutedOliveDark)),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${i + 1}. ${steps[i].$2}', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(steps[i].$3, style: theme.textTheme.bodyMedium),
                ])),
              ])),
              const SizedBox(height: AppSpacing.sm),
            ],
            const SizedBox(height: AppSpacing.md),
            StudioCard(backgroundColor: AppColors.warmGreySurface, child: Row(children: [
              const Icon(Icons.photo_camera_outlined, size: 28),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(
                '${settings.photosPerSession} photos • ${settings.countdownSeconds}-second countdown • ${settings.experienceMode.label}',
                style: theme.textTheme.titleSmall,
              )),
            ])),
            const SizedBox(height: AppSpacing.xl),
            StudioButton(label: 'I’m Ready — Start Camera', icon: Icons.camera_alt_outlined,
              largeKiosk: true, isExpanded: true, onPressed: () => context.push(AppRoutes.operatorCapture)),
            const SizedBox(height: AppSpacing.sm),
            TextButton(onPressed: () => context.go(AppRoutes.welcome), child: const Text('Back to welcome screen')),
          ],
        )),
      ))),
    );
  }
}
