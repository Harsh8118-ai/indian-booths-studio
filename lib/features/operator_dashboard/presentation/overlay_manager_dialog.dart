import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers/studio_providers.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../core/storage/media_storage_service.dart';
import '../../../domain/events/event_models.dart';
import '../../../domain/templates/template_models.dart';

class OverlayManagerDialog extends ConsumerStatefulWidget {
  const OverlayManagerDialog({
    required this.event,
    required this.template,
    super.key,
  });

  final StudioEvent event;
  final TemplateDefinition template;

  @override
  ConsumerState<OverlayManagerDialog> createState() => _OverlayManagerDialogState();
}

class _OverlayManagerDialogState extends ConsumerState<OverlayManagerDialog> {
  final _uuid = const Uuid();
  late List<TemplateOverlayLayer> _layers;
  OverlayAssetRole _role = OverlayAssetRole.frame;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _layers = [...widget.template.overlayLayers];
  }

  Future<void> _importAsset() async {
    if (_busy) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final bytes = picked.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('The selected image could not be read.');
      }
      if (bytes.length > 20 * 1024 * 1024) {
        throw StateError('Choose an image smaller than 20 MB.');
      }
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw StateError('This image format is not supported. Choose PNG, JPG or WebP.');
      }
      if (decoded.width > 12000 || decoded.height > 12000) {
        throw StateError('Image dimensions are too large (maximum 12,000 px).');
      }
      setState(() => _busy = true);
      final extension = picked.extension?.toLowerCase() ?? 'png';
      final safeExtension = ['png', 'jpg', 'jpeg', 'webp'].contains(extension)
          ? extension
          : 'png';
      final filename = 'overlay_${_uuid.v4()}.$safeExtension';
      final stored = await ref.read(mediaStorageServiceProvider)
          .writeEventTemplateAssetAtomically(
        eventId: widget.event.id,
        fileName: filename,
        bytes: Uint8List.fromList(bytes),
      );
      final canvasW = widget.template.canvasWidthPx;
      final canvasH = widget.template.canvasHeightPx;
      final scale = (canvasW / decoded.width).clamp(0.01, 1.0);
      final width = (decoded.width * scale).round().clamp(1, canvasW);
      final height = (decoded.height * scale).round().clamp(1, canvasH);
      setState(() {
        _layers.add(TemplateOverlayLayer(
          assetId: _uuid.v4(),
          relativePath: stored.relativePath,
          role: _role,
          xPx: 0,
          yPx: 0,
          widthPx: width,
          heightPx: height,
          zIndex: _layers.length,
        ));
        _busy = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not import overlay: $error')),
        );
      }
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final template = TemplateDefinition(
        id: widget.template.id,
        name: widget.template.name,
        printFormat: widget.template.printFormat,
        canvasWidthPx: widget.template.canvasWidthPx,
        canvasHeightPx: widget.template.canvasHeightPx,
        dpi: widget.template.dpi,
        photoSlots: widget.template.photoSlots,
        eventId: widget.event.id,
        backgroundAssetPath: widget.template.backgroundAssetPath,
        overlayAssetPath: widget.template.overlayAssetPath,
        overlayLayers: _layers,
        isBuiltin: widget.template.isBuiltin,
      );
      await ref.read(templateRepositoryProvider).saveForEvent(widget.event.id, template);
      final activeId = await ref.read(templateRepositoryProvider).activeTemplateId(widget.event.id);
      if (activeId == widget.template.id) {
        await ref.read(templateRepositoryProvider).setActive(widget.event.id, widget.template.id);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save overlay setup: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Template Overlay Manager'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.template.name} • ${widget.event.name}'),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Transparent PNG frames, logos and decorative assets are stored inside this event workspace.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<OverlayAssetRole>(
                    value: _role,
                    decoration: const InputDecoration(labelText: 'New asset role'),
                    items: OverlayAssetRole.values.map((role) => DropdownMenuItem(
                      value: role,
                      child: Text(role.name[0].toUpperCase() + role.name.substring(1)),
                    )).toList(),
                    onChanged: _busy ? null : (value) {
                      if (value != null) setState(() => _role = value);
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton.icon(
                  onPressed: _busy ? null : _importAsset,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Import'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (_layers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Center(child: Text('No overlay assets added yet.')),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _layers.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final layer = _layers[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.layers_outlined),
                      title: Text(layer.relativePath.split('/').last),
                      subtitle: Text(
                        '${layer.role.name} • ${layer.widthPx} × ${layer.heightPx} px • opacity ${(layer.opacity * 100).round()}%',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove layer',
                        onPressed: _busy ? null : () => setState(() => _layers.removeAt(index)),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    );
                  },
                ),
              ),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Save overlays')),
      ],
    );
  }
}
