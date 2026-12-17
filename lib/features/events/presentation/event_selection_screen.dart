import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_router.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../domain/events/event_models.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/studio_button.dart';
import '../../../shared/widgets/studio_card.dart';
import '../../../shared/widgets/studio_status_badge.dart';
import '../../../shared/widgets/studio_text_field.dart';
import '../application/event_controller.dart';

class EventSelectionScreen extends ConsumerStatefulWidget {
  const EventSelectionScreen({super.key});

  @override
  ConsumerState<EventSelectionScreen> createState() =>
      _EventSelectionScreenState();
}

class _EventSelectionScreenState extends ConsumerState<EventSelectionScreen> {
  Future<void> _showCreateEventDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _CreateEventDialog(),
    );
  }

  Future<void> _confirmDeleteEvent(StudioEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Event Workspace?'),
        content: Text(
          'This permanently deletes "${event.name}", its sessions, print records, '
          'and isolated local media directory (${event.workspaceRelativePath}). '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.statusError,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(eventControllerProvider.notifier).deleteEvent(event.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(eventControllerProvider);
    final activeId = state.activeEvent?.id;

    return Scaffold(
      backgroundColor: AppColors.ivoryBackground,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to Dashboard',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(AppRoutes.operatorDashboard),
        ),
        title: const Text('Event Selection'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: StudioButton(
              label: 'New Event',
              icon: Icons.add,
              onPressed: _showCreateEventDialog,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(
                    title: 'Isolated Event Workspaces',
                    subtitle:
                        'Switch between events without sharing media, templates, or print queues.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (state.events.isEmpty)
                    StudioCard(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No Events Created Yet',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Create your first event workspace to configure booth '
                            'experience settings, print formats, and guest welcome branding.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          StudioButton(
                            label: 'Create First Event',
                            icon: Icons.add_circle_outline,
                            onPressed: _showCreateEventDialog,
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final event in state.events) ...[
                          _EventTile(
                            event: event,
                            isActive: event.id == activeId,
                            onActivate: () => ref
                                .read(eventControllerProvider.notifier)
                                .selectActiveEvent(event.id),
                            onArchive: () => ref
                                .read(eventControllerProvider.notifier)
                                .archiveEvent(event.id),
                            onDelete: () => _confirmDeleteEvent(event),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateEventDialog extends ConsumerStatefulWidget {
  const _CreateEventDialog();

  @override
  ConsumerState<_CreateEventDialog> createState() => _CreateEventDialogState();
}

class _CreateEventDialogState extends ConsumerState<_CreateEventDialog> {
  final _nameController = TextEditingController();
  EventType _selectedType = EventType.wedding;
  ExperienceMode _selectedExperience = ExperienceMode.standard;
  PrintFormat _selectedFormat = PrintFormat.standard4x6;
  PrintApprovalMode _selectedApproval = PrintApprovalMode.guest;
  int _photosPerSession = 4;
  String? _validationError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _validationError = 'Please enter an event name.');
      return;
    }

    setState(() {
      _validationError = null;
      _isSubmitting = true;
    });

    await ref.read(eventControllerProvider.notifier).createEvent(
          name: name,
          eventType: _selectedType,
          eventDate: DateTime.now(),
          settings: EventSettings(
            experienceMode: _selectedExperience,
            photosPerSession: _photosPerSession,
            printFormat: _selectedFormat,
            printApprovalMode: _selectedApproval,
          ),
        );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create Event Workspace'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudioTextField(
                label: 'Event Name',
                controller: _nameController,
                hintText: 'e.g. Kapoor Wedding Reception',
                errorText: _validationError,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<EventType>(
                initialValue: _selectedType,
                decoration: const InputDecoration(labelText: 'Event Type'),
                items: [
                  for (final type in EventType.values)
                    DropdownMenuItem(value: type, child: Text(type.label)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _selectedType = value);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<ExperienceMode>(
                initialValue: _selectedExperience,
                decoration:
                    const InputDecoration(labelText: 'Booth Experience'),
                items: [
                  for (final mode in ExperienceMode.values)
                    DropdownMenuItem(value: mode, child: Text(mode.label)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedExperience = value);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<PrintFormat>(
                initialValue: _selectedFormat,
                decoration: const InputDecoration(labelText: 'Print Format'),
                items: [
                  for (final format in PrintFormat.values)
                    DropdownMenuItem(value: format, child: Text(format.label)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _selectedFormat = value);
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<int>(
                initialValue: _photosPerSession,
                decoration:
                    const InputDecoration(labelText: 'Photos Per Sequence'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 Photo')),
                  DropdownMenuItem(value: 3, child: Text('3 Photos')),
                  DropdownMenuItem(value: 4, child: Text('4 Photos')),
                  DropdownMenuItem(value: 6, child: Text('6 Photos')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _photosPerSession = value);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<PrintApprovalMode>(
                initialValue: _selectedApproval,
                decoration:
                    const InputDecoration(labelText: 'Print Approval Mode'),
                items: [
                  for (final mode in PrintApprovalMode.values)
                    DropdownMenuItem(value: mode, child: Text(mode.label)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _selectedApproval = value);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: const Text('Create & Activate'),
        ),
      ],
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    required this.isActive,
    required this.onActivate,
    required this.onArchive,
    required this.onDelete,
  });

  final StudioEvent event;
  final bool isActive;
  final VoidCallback onActivate;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isArchived = event.status == EventStatus.archived;
    final dateText = DateFormat.yMMMd().format(event.eventDate.toLocal());

    return StudioCard(
      borderColor: isActive ? AppColors.mutedOlive : AppColors.hairlineBorder,
      backgroundColor:
          isActive ? AppColors.mutedOliveSoft : AppColors.ivoryElevated,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  event.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              StudioStatusBadge(
                label: isActive ? 'Active Workspace' : event.status.label,
                tone: isActive
                    ? StudioBadgeTone.success
                    : isArchived
                        ? StudioBadgeTone.neutral
                        : StudioBadgeTone.accent,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${event.eventType.label} • $dateText • '
            '${event.settings.experienceMode.label} • '
            '${event.settings.photosPerSession} shots • '
            '${event.settings.printFormat.label}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Workspace Path: ${event.workspaceRelativePath}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (!isActive && !isArchived)
                StudioButton(
                  label: 'Activate Event',
                  icon: Icons.check_circle_outline,
                  onPressed: onActivate,
                ),
              if (!isArchived)
                StudioButton(
                  label: 'Archive',
                  icon: Icons.archive_outlined,
                  variant: StudioButtonVariant.secondary,
                  onPressed: onArchive,
                ),
              StudioButton(
                label: 'Delete',
                icon: Icons.delete_outline,
                variant: StudioButtonVariant.destructive,
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
