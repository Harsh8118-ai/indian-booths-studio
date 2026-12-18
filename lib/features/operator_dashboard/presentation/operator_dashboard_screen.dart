import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/providers/studio_providers.dart';
import '../../../app/router/app_router.dart';
import '../../../core/config/app_constants.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../domain/camera/camera_driver.dart';
import '../../../domain/events/event_models.dart';
import '../../../domain/printing/printer_adapter.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/studio_button.dart';
import '../../../shared/widgets/studio_card.dart';
import '../../../shared/widgets/studio_nav_rail.dart';
import '../../../shared/widgets/studio_status_badge.dart';
import '../../events/application/event_controller.dart';
import '../../operator_auth/application/operator_auth_controller.dart';
import '../../../domain/templates/template_catalog.dart';
import '../../../domain/templates/template_models.dart';

class OperatorDashboardScreen extends ConsumerStatefulWidget {
  const OperatorDashboardScreen({super.key});

  @override
  ConsumerState<OperatorDashboardScreen> createState() =>
      _OperatorDashboardScreenState();
}

class _OperatorDashboardScreenState
    extends ConsumerState<OperatorDashboardScreen> {
  int _selectedSection = 0;

  static const _navItems = <StudioNavItem>[
    StudioNavItem(
      label: 'Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
    ),
    StudioNavItem(
      label: 'Camera',
      icon: Icons.camera_alt_outlined,
      selectedIcon: Icons.camera_alt,
    ),
    StudioNavItem(
      label: 'Printer',
      icon: Icons.print_outlined,
      selectedIcon: Icons.print,
    ),
    StudioNavItem(
      label: 'Templates',
      icon: Icons.view_quilt_outlined,
      selectedIcon: Icons.view_quilt,
    ),
    StudioNavItem(
      label: 'Gallery',
      icon: Icons.photo_library_outlined,
      selectedIcon: Icons.photo_library,
    ),
  ];

  void _lockAndReturnToGuest() {
    ref.read(operatorAuthProvider.notifier).lockOperatorMode();
    context.go(AppRoutes.welcome);
  }

  @override
  Widget build(BuildContext context) {
    final eventsState = ref.watch(eventControllerProvider);
    final activeEvent = eventsState.activeEvent;
    final cameraSnapshot = ref.watch(cameraDriverProvider).currentSnapshot;
    final printerSnapshot = ref.watch(printerAdapterProvider).currentSnapshot;

    return StudioAdaptiveShell(
      items: _navItems,
      selectedIndex: _selectedSection,
      onSelected: (index) => setState(() => _selectedSection = index),
      appBar: AppBar(
        title: Text(_navItems[_selectedSection].label),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: StudioButton(
              label: 'Events',
              icon: Icons.event_note_outlined,
              variant: StudioButtonVariant.secondary,
              onPressed: () => context.go(AppRoutes.operatorEvents),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.go(AppRoutes.operatorSettings),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: IconButton(
              tooltip: 'Lock & Guest Welcome',
              icon: const Icon(Icons.lock_outline),
              onPressed: _lockAndReturnToGuest,
            ),
          ),
        ],
      ),
      railHeader: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.mutedOliveSoft,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: const Icon(
              Icons.camera_outlined,
              color: AppColors.mutedOliveDark,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'STUDIO',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.4,
                  color: AppColors.charcoalInk,
                ),
          ),
        ],
      ),
      railFooter: IconButton(
        tooltip: 'Settings',
        icon: const Icon(Icons.settings_outlined),
        onPressed: () => context.go(AppRoutes.operatorSettings),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: switch (_selectedSection) {
          0 => _OverviewTab(
              activeEvent: activeEvent,
              cameraSnapshot: cameraSnapshot,
              printerSnapshot: printerSnapshot,
              onManageEvents: () => context.go(AppRoutes.operatorEvents),
              onOpenSettings: () => context.go(AppRoutes.operatorSettings),
              onOpenGuestWelcome: _lockAndReturnToGuest,
            ),
          1 => _CameraTab(
              activeEvent: activeEvent,
              cameraSnapshot: cameraSnapshot,
              onStartCapture: () => context.push(AppRoutes.operatorCapture),
            ),
          2 => _PrinterTab(
              activeEvent: activeEvent,
              printerSnapshot: printerSnapshot,
            ),
          3 => _TemplatesTab(activeEvent: activeEvent),
          _ => _GalleryTab(activeEvent: activeEvent),
        },
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.activeEvent,
    required this.cameraSnapshot,
    required this.printerSnapshot,
    required this.onManageEvents,
    required this.onOpenSettings,
    required this.onOpenGuestWelcome,
  });

  final StudioEvent? activeEvent;
  final CameraHealthSnapshot cameraSnapshot;
  final PrinterHealthSnapshot printerSnapshot;
  final VoidCallback onManageEvents;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenGuestWelcome;

  @override
  Widget build(BuildContext context) {
    final stats = activeEvent?.statistics ?? const EventStatistics();
    final dateText = activeEvent != null
        ? DateFormat.yMMMd().format(activeEvent!.eventDate.toLocal())
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Operator Overview',
          subtitle: 'Live booth workspace, hardware readiness, and quick actions.',
          trailing: StudioButton(
            label: 'Manage Events',
            icon: Icons.swap_horiz,
            onPressed: onManageEvents,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        StudioCard(
          backgroundColor: AppColors.warmGreySurface,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StudioStatusBadge(
                      label: activeEvent != null
                          ? 'Active Event Workspace'
                          : 'No Event Selected',
                      tone: activeEvent != null
                          ? StudioBadgeTone.success
                          : StudioBadgeTone.warning,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      activeEvent?.name ?? 'Create or activate an event to begin',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      activeEvent != null
                          ? '${activeEvent!.eventType.label} • $dateText • '
                              '${activeEvent!.settings.experienceMode.label}'
                          : 'Each event maintains isolated media, sessions, templates, and statistics.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              StudioButton(
                label: activeEvent != null ? 'Switch Event' : 'Create Event',
                variant: StudioButtonVariant.secondary,
                onPressed: onManageEvents,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            _MetricCard(
              label: 'Total Sessions',
              value: '${stats.totalSessions}',
              icon: Icons.people_outline,
            ),
            _MetricCard(
              label: 'Captured Photos',
              value: '${stats.totalPhotos}',
              icon: Icons.photo_outlined,
            ),
            _MetricCard(
              label: 'Captured Videos',
              value: '${stats.totalVideos}',
              icon: Icons.videocam_outlined,
            ),
            _MetricCard(
              label: 'Completed Prints',
              value: '${stats.completedPrintJobs}',
              icon: Icons.print_outlined,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final useColumns = constraints.maxWidth >= 740;
            final cameraCard = _HardwareSummaryCard(
              title: 'Camera Hardware',
              statusLabel: cameraSnapshot.status.name.toUpperCase(),
              message: cameraSnapshot.statusMessage,
              icon: Icons.camera_alt_outlined,
            );
            final printerCard = _HardwareSummaryCard(
              title: 'Printer Hardware',
              statusLabel: printerSnapshot.status.name.toUpperCase(),
              message: printerSnapshot.statusMessage,
              icon: Icons.print_outlined,
            );
            if (!useColumns) {
              return Column(
                children: [
                  cameraCard,
                  const SizedBox(height: AppSpacing.md),
                  printerCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cameraCard),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: printerCard),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        StudioCard(
          child: Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Operator Shortcuts',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Storage monitor, PIN lock, and kiosk transition controls.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  StudioButton(
                    label: 'Application Settings',
                    icon: Icons.tune,
                    variant: StudioButtonVariant.secondary,
                    onPressed: onOpenSettings,
                  ),
                  StudioButton(
                    label: 'Lock & Launch Welcome',
                    icon: Icons.lock_outline,
                    variant: StudioButtonVariant.tonal,
                    onPressed: onOpenGuestWelcome,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      child: StudioCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.warmGreySurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Icon(icon, size: 20, color: AppColors.charcoalInk),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: Theme.of(context).textTheme.headlineSmall),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HardwareSummaryCard extends StatelessWidget {
  const _HardwareSummaryCard({
    required this.title,
    required this.statusLabel,
    required this.message,
    required this.icon,
  });

  final String title;
  final String statusLabel;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return StudioCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.charcoalInk),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              StudioStatusBadge(
                label: statusLabel,
                tone: StudioBadgeTone.warning,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _CameraTab extends StatelessWidget {
  const _CameraTab({
    required this.activeEvent,
    required this.cameraSnapshot,
    required this.onStartCapture,
  });

  final StudioEvent? activeEvent;
  final CameraHealthSnapshot cameraSnapshot;
  final VoidCallback onStartCapture;

  @override
  Widget build(BuildContext context) {
    final settings = activeEvent?.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Camera Engine',
          subtitle:
              'Hardware-agnostic camera abstraction (Built-in mobile & external DSLR bridge).',
        ),
        const SizedBox(height: AppSpacing.lg),
        StudioCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Active Camera Adapter',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  StudioStatusBadge(
                    label: cameraSnapshot.status.name.toUpperCase(),
                    tone: StudioBadgeTone.warning,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                cameraSnapshot.statusMessage,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              if (settings != null)
                Text(
                  'Configured Capture Profile: ${settings.photosPerSession} shots • '
                  '${settings.countdownSeconds}s countdown • '
                  'Retakes ${settings.allowRetakes ? "Enabled (max ${settings.maxRetakes})" : "Disabled"}',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                Text(
                  'Select an active event to view capture profile settings.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: AppSpacing.lg),
              StudioButton(
                label: 'Open Capture Studio',
                icon: Icons.camera_alt,
                onPressed: activeEvent == null ? null : onStartCapture,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PrinterTab extends StatelessWidget {
  const _PrinterTab({
    required this.activeEvent,
    required this.printerSnapshot,
  });

  final StudioEvent? activeEvent;
  final PrinterHealthSnapshot printerSnapshot;

  @override
  Widget build(BuildContext context) {
    final settings = activeEvent?.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Printing Engine & Queue',
          subtitle:
              'Idempotent print job queue with honest hardware completion reporting.',
        ),
        const SizedBox(height: AppSpacing.lg),
        StudioCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Printer Status',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  StudioStatusBadge(
                    label: printerSnapshot.status.name.toUpperCase(),
                    tone: StudioBadgeTone.warning,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                printerSnapshot.statusMessage,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                settings != null
                    ? 'Format: ${settings.printFormat.label} • '
                        'Default Copies: ${settings.defaultPrintCopies} • '
                        'Mode: ${settings.printApprovalMode.label}'
                    : 'No active event selected. Queue is empty (0 pending jobs).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TemplatesTab extends ConsumerWidget {
  const _TemplatesTab({required this.activeEvent});

  final StudioEvent? activeEvent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = activeEvent;
    if (event == null) {
      return const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(title: 'Template Library', subtitle: 'Select an active event to manage its print layout.'),
        SizedBox(height: AppSpacing.lg), StudioCard(child: Text('No active event selected.'))
      ]);
    }
    final templates = ref.watch(_eventTemplatesProvider(event.id));
    final activeId = ref.watch(_activeTemplateIdProvider(event.id));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(title: 'Template Library', subtitle: 'Choose the print layout used for new capture sessions.', trailing: StudioStatusBadge(label: event.settings.printFormat.label, tone: StudioBadgeTone.accent)),
      const SizedBox(height: AppSpacing.lg),
      templates.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => StudioCard(child: Text('Could not load templates: ' + error.toString())),
        data: (items) {
          final available = items.where((item) => item.printFormat == event.settings.printFormat && item.photoSlots.length == event.settings.photosPerSession).toList();
          final builtin = TemplateCatalog.builtIns(format: event.settings.printFormat, photoCount: event.settings.photosPerSession).single;
          if (!available.any((item) => item.id == builtin.id)) available.add(builtin);
          return Wrap(spacing: AppSpacing.md, runSpacing: AppSpacing.md, children: available.map((template) {
            final selected = activeId.valueOrNull == template.id;
            return SizedBox(width: 320, child: StudioCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: Text(template.name, style: Theme.of(context).textTheme.titleMedium)), if (selected) const StudioStatusBadge(label: 'ACTIVE', tone: StudioBadgeTone.success)]),
              const SizedBox(height: AppSpacing.sm),
              Text(template.canvasWidthPx.toString() + ' × ' + template.canvasHeightPx.toString() + ' px • ' + template.dpi.toString() + ' DPI'),
              Text(template.photoSlots.length.toString() + ' photo slots • ' + template.printFormat.label),
              const SizedBox(height: AppSpacing.md),
              StudioButton(label: selected ? 'Selected' : 'Use This Template', icon: selected ? Icons.check_circle : Icons.check, variant: selected ? StudioButtonVariant.tonal : StudioButtonVariant.primary, onPressed: selected ? null : () async {
                try {
                  final repository = ref.read(templateRepositoryProvider);
                  await repository.saveForEvent(event.id, TemplateDefinition(id: template.id, name: template.name, printFormat: template.printFormat, canvasWidthPx: template.canvasWidthPx, canvasHeightPx: template.canvasHeightPx, dpi: template.dpi, photoSlots: template.photoSlots, eventId: event.id, isBuiltin: template.isBuiltin));
                  await repository.setActive(event.id, template.id);
                  ref.invalidate(_eventTemplatesProvider(event.id));
                  ref.invalidate(_activeTemplateIdProvider(event.id));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(template.name + ' is now active.')));
                } catch (error) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not activate template: ' + error.toString())));
                }
              })
            ])));
          }).toList());
        }
      )
    ]);
  }
}

final _eventTemplatesProvider = FutureProvider.family((ref, String eventId) => ref.watch(templateRepositoryProvider).listForEvent(eventId));
final _activeTemplateIdProvider = FutureProvider.family((ref, String eventId) => ref.watch(templateRepositoryProvider).activeTemplateId(eventId));

class _GalleryTab extends StatelessWidget {
  const _GalleryTab({required this.activeEvent});

  final StudioEvent? activeEvent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Event Gallery & Sessions',
          subtitle: 'Strictly isolated per-event local media workspace.',
        ),
        const SizedBox(height: AppSpacing.lg),
        StudioCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                activeEvent != null
                    ? 'Workspace: ${activeEvent!.workspaceRelativePath}'
                    : 'No Active Event Workspace',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                activeEvent != null
                    ? '0 captured sessions in "${activeEvent!.name}". '
                        'Originals, edited frames, compositions, and videos will appear '
                        'here once Phase 1A capture is enabled.'
                    : 'Create or activate an event in Event Selection to inspect its isolated gallery.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
