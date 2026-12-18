import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/app_router.dart';
import '../../../app/providers/studio_providers.dart';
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
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(eventControllerProvider).activeEvent;
    final auth = ref.watch(operatorAuthProvider);
    final theme = Theme.of(context);
    final settings = event?.settings;
    final brandingFuture = event == null ? null : ref.read(mediaStorageServiceProvider).readGuestBranding(event.id);
    return Scaffold(
      backgroundColor: AppColors.ivoryBackground,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 600;
          return Stack(children: [
            Positioned(
              top: compact ? -90 : -150, right: compact ? -90 : -150,
              child: Container(
                width: compact ? 260 : 420, height: compact ? 260 : 420,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.mutedOliveSoft.withValues(alpha: .65)),
              ),
            ),
            Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                child: Row(children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(color: AppColors.charcoalInk, borderRadius: BorderRadius.circular(13)),
                    child: FutureBuilder<Map<String, String>>(future: brandingFuture, builder: (context, snapshot) => Icon(Icons.camera_alt_outlined, color: Colors.white)),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('INDIAN BOOTHS', style: theme.textTheme.labelLarge?.copyWith(letterSpacing: 1.8, fontWeight: FontWeight.w700)),
                    Text('STUDIO EXPERIENCE', style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.4, color: AppColors.charcoalSecondary)),
                  ])),
                  IconButton(
                    tooltip: auth.isAuthenticated ? 'Operator dashboard' : 'Operator access',
                    onPressed: () => context.go(auth.isAuthenticated ? AppRoutes.operatorDashboard : AppRoutes.operatorLogin),
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                  ),
                ]),
              ),
              Expanded(child: Center(child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FutureBuilder<Map<String, String>>(
                      future: brandingFuture,
                      builder: (context, snapshot) {
                        final accent = _paletteAccent(snapshot.data?['theme'] ?? 'ivory');
                        return Icon(Icons.auto_awesome_outlined, size: 1, color: accent);
                      },
                    ),
                    StudioStatusBadge(
                      label: event == null ? 'BOOTH IS GETTING READY' : 'YOU ARE AT A LIVE EVENT',
                      tone: event == null ? StudioBadgeTone.warning : StudioBadgeTone.success,
                      icon: event == null ? Icons.event_busy_outlined : Icons.auto_awesome_outlined,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (event != null) FutureBuilder<Map<String, String>>(
                      future: brandingFuture,
                      builder: (context, snapshot) {
                        final branding = snapshot.data ?? const <String, String>{};
                        final logoPath = branding['logoPath'];
                        return Column(children: [
                          if (logoPath != null && logoPath.isNotEmpty)
                            FutureBuilder<File>(
                              future: ref.read(mediaStorageServiceProvider).resolveScopedFile(eventId: event.id, relativePath: logoPath),
                              builder: (context, fileSnapshot) => fileSnapshot.hasData && fileSnapshot.data!.existsSync()
                                  ? Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: Image.file(fileSnapshot.data!, height: 88, fit: BoxFit.contain))
                                  : const SizedBox.shrink(),
                            ),
                        ]);
                      },
                    ),
                    Text(event?.name ?? AppConstants.appName, textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700, height: 1.08)),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      event == null ? 'A photo experience made for the moments worth remembering.' : 'Step in, strike a pose and make a memory.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(color: AppColors.charcoalSecondary),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    if (event != null) FutureBuilder<Map<String, String>>(
                      future: brandingFuture,
                      builder: (context, snapshot) {
                        final subtitle = snapshot.data?['welcomeSubtitle'];
                        return subtitle == null || subtitle.isEmpty ? const SizedBox.shrink() : Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Text(subtitle, textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(color: AppColors.charcoalSecondary)),
                        );
                      },
                    ),
                    if (event != null)
                      StudioCard(padding: const EdgeInsets.all(AppSpacing.lg), child: Wrap(
                        alignment: WrapAlignment.spaceEvenly, runSpacing: AppSpacing.md,
                        children: [
                          _ExperienceDetail(icon: Icons.camera_alt_outlined, label: 'EXPERIENCE', value: settings!.experienceMode.label),
                          _ExperienceDetail(icon: Icons.photo_library_outlined, label: 'YOUR PHOTOS', value: '${settings.photosPerSession} shots'),
                          _ExperienceDetail(icon: Icons.timer_outlined, label: 'COUNTDOWN', value: '${settings.countdownSeconds} seconds'),
                          _ExperienceDetail(icon: Icons.print_outlined, label: 'PRINT', value: settings.printFormat.label),
                        ],
                      ))
                    else
                      const StudioCard(child: Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: Text('The booth is not configured yet. Please ask the event host to prepare the experience.', textAlign: TextAlign.center),
                      )),
                    const SizedBox(height: AppSpacing.xl),
                    SizedBox(width: compact ? double.infinity : 420, child: StudioButton(
                      label: event == null ? 'Experience Coming Soon' : 'Start Your Photo Experience',
                      icon: Icons.arrow_forward_rounded, largeKiosk: true, isExpanded: true,
                      onPressed: event == null ? null : () => context.push(AppRoutes.guestReady),
                    )),
                    const SizedBox(height: AppSpacing.md),
                    Text('A LITTLE MOMENT. A LIFETIME OF MEMORIES.', textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.6, color: AppColors.charcoalSecondary)),
                  ],
                )),
              ))),
              Padding(padding: const EdgeInsets.all(AppSpacing.md), child: Text(
                'Please ask the booth attendant if you need assistance.',
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.charcoalSecondary),
              )),
            ]),
          ]);
        }),
      ),
    );
  }
}

Color _paletteAccent(String palette) {
  switch (palette) {
    case 'midnight': return const Color(0xFF9CB7D8);
    case 'blush': return const Color(0xFFB96F7D);
    case 'emerald': return const Color(0xFF4D806B);
    case 'champagne': return const Color(0xFFB18A50);
    default: return AppColors.mutedOliveDark;
  }
}

class _ExperienceDetail extends StatelessWidget {
  const _ExperienceDetail({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => SizedBox(width: 145, child: Column(children: [
    Icon(icon, size: 23, color: AppColors.mutedOliveDark),
    const SizedBox(height: AppSpacing.xs),
    Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 1)),
    const SizedBox(height: 3),
    Text(value, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
  ]));
}
