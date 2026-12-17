import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../core/config/app_constants.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../shared/widgets/studio_button.dart';
import '../../../shared/widgets/studio_card.dart';
import '../../../shared/widgets/studio_status_badge.dart';
import '../../events/application/event_controller.dart';
import '../../operator_auth/application/operator_auth_controller.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  void _handleStartExperience(BuildContext context, bool hasActiveEvent) {
    if (!hasActiveEvent) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Event Setup Required'),
          content: const Text(
            'No active event workspace is selected yet. Open Operator Access '
            'to create or activate an event before starting guest sessions.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                context.go(AppRoutes.operatorLogin);
              },
              child: const Text('Operator Access'),
            ),
          ],
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Capture Pipeline Pending Phase 1A'),
        content: const Text(
          'Your active event is ready, and the guest capture flow '
          '(live camera preview, countdown sequence, and 300 DPI composition) '
          'will be enabled once Phase 1A Camera & Capture Engines are integrated.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final eventsState = ref.watch(eventControllerProvider);
    final authState = ref.watch(operatorAuthProvider);
    final activeEvent = eventsState.activeEvent;

    return Scaffold(
      backgroundColor: AppColors.ivoryBackground,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StudioStatusBadge(
                    label: activeEvent != null
                        ? activeEvent.name
                        : 'No Active Event',
                    tone: activeEvent != null
                        ? StudioBadgeTone.accent
                        : StudioBadgeTone.neutral,
                    icon: activeEvent != null
                        ? Icons.event_available_outlined
                        : Icons.event_busy_outlined,
                  ),
                  StudioButton(
                    label: authState.isAuthenticated
                        ? 'Operator Dashboard'
                        : 'Operator Access',
                    icon: Icons.admin_panel_settings_outlined,
                    variant: StudioButtonVariant.secondary,
                    onPressed: () {
                      context.go(
                        authState.isAuthenticated
                            ? AppRoutes.operatorDashboard
                            : AppRoutes.operatorLogin,
                      );
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: StudioCard(
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppColors.warmGreySurface,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusLg),
                              border:
                                  Border.all(color: AppColors.hairlineBorder),
                            ),
                            child: const Icon(
                              Icons.photo_camera_front_outlined,
                              size: 30,
                              color: AppColors.charcoalInk,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            AppConstants.brandOwner.toUpperCase(),
                            style: textTheme.labelMedium?.copyWith(
                              letterSpacing: 2.2,
                              color: AppColors.mutedOliveDark,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            activeEvent?.name ?? AppConstants.appName,
                            textAlign: TextAlign.center,
                            style: textTheme.displaySmall,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            activeEvent != null
                                ? '${activeEvent.settings.experienceMode.label} • '
                                    '${activeEvent.settings.photosPerSession} Photos • '
                                    '${activeEvent.settings.printFormat.label}'
                                : 'Welcome to Indian Booths Studio. Tap Operator Access '
                                    'to configure an event workspace and booth settings.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodyLarge?.copyWith(
                              color: AppColors.charcoalSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          StudioButton(
                            label: 'Start Photo Experience',
                            icon: Icons.touch_app_outlined,
                            largeKiosk: true,
                            isExpanded: true,
                            onPressed: () => _handleStartExperience(
                              context,
                              activeEvent != null,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'Offline-First Kiosk Mode • Administrative settings remain locked',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
