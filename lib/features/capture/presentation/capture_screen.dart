import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../app/providers/studio_providers.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../core/storage/media_storage_service.dart';
import '../../../domain/camera/camera_driver.dart';
import '../../../domain/events/event_models.dart';
import '../../../hardware/camera/mobile_camera_driver.dart';
import '../../events/application/event_controller.dart';
import '../../../domain/templates/template_catalog.dart';
import '../../../domain/templates/template_models.dart';
import '../../../domain/templates/template_overlay_assets.dart';

class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen>
    with WidgetsBindingObserver {
  final _uuid = const Uuid();
  final List<StoredMediaFile> _photos = [];
  final List<String> _captureIds = [];
  CameraDeviceInfo? _selectedCamera;
  String? _sessionId;
  String? _error;
  int _countdown = 0;
  int _retakesUsed = 0;
  bool _connecting = false;
  bool _capturing = false;
  bool _sessionPersisted = false;
  TemplateDefinition? _sessionTemplate;
  bool _composing = false;

  MobileCameraDriver get _driver => ref.read(mobileCameraDriverProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _connectCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _driver.disconnect();
    } else if (state == AppLifecycleState.resumed && _selectedCamera != null) {
      _connectCamera(preferred: _selectedCamera);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _driver.disconnect();
    super.dispose();
  }

  Future<void> _connectCamera({CameraDeviceInfo? preferred}) async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final devices = await _driver.discoverCameras();
      if (devices.isEmpty) {
        throw StateError('No built-in camera is available on this device.');
      }
      final selected = preferred ??
          devices.firstWhere(
            (device) => device.category == CameraCategory.builtInRear,
            orElse: () => devices.first,
          );
      await _driver.connect(selected);
      if (!mounted) return;
      setState(() {
        _selectedCamera = selected;
        _connecting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _connecting = false;
      });
    }
  }

  Future<void> _switchCamera() async {
    final devices = _driver.discoveredDevices;
    if (devices.length < 2 || _connecting || _capturing) return;
    final currentIndex = devices.indexWhere((d) => d.id == _selectedCamera?.id);
    final next = devices[(currentIndex + 1) % devices.length];
    await _connectCamera(preferred: next);
  }

  Future<TemplateDefinition> _resolveTemplate(StudioEvent event) async {
    final repository = ref.read(templateRepositoryProvider);
    final items = await repository.listForEvent(event.id);
    final activeId = await repository.activeTemplateId(event.id);
    for (final item in items) {
      if (item.id == activeId &&
          item.printFormat == event.settings.printFormat &&
          item.photoSlots.length == event.settings.photosPerSession) {
        return item;
      }
    }
    final builtin = TemplateCatalog.builtIns(
      format: event.settings.printFormat,
      photoCount: event.settings.photosPerSession,
    ).single;
    await repository.saveForEvent(event.id, TemplateDefinition(
      id: builtin.id,
      name: builtin.name,
      printFormat: builtin.printFormat,
      canvasWidthPx: builtin.canvasWidthPx,
      canvasHeightPx: builtin.canvasHeightPx,
      dpi: builtin.dpi,
      photoSlots: builtin.photoSlots,
      eventId: event.id,
      isBuiltin: true,
    ));
    await repository.setActive(event.id, builtin.id);
    return builtin;
  }

  Future<void> _ensureSession(StudioEvent event) async {
    if (_sessionPersisted) return;
    _sessionTemplate ??= await _resolveTemplate(event);
    final db = ref.read(studioDatabaseProvider);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    await db.customStatement(
      'INSERT INTO sessions (id, event_id, template_id, session_type, target_shot_count, state, final_composition_path, preview_composition_path, approved_for_slideshow, started_at, completed_at, updated_at, recovered_from_crash) '
      'VALUES (?, ?, ?, ?, ?, ?, NULL, NULL, 0, ?, NULL, ?, 0)',
      [
        _sessionId,
        event.id,
        _sessionTemplate?.id,
        event.settings.experienceMode.name,
        event.settings.photosPerSession,
        'capturing',
        now,
        now,
      ],
    );
    _sessionPersisted = true;
  }

  Future<void> _composeSession(StudioEvent event) async {
    final template = _sessionTemplate;
    final sessionId = _sessionId;
    if (template == null || sessionId == null || _photos.length != template.photoSlots.length) return;
    if (mounted) setState(() => _composing = true);
    final tempPath = p.join(Directory.systemTemp.path, 'ibs_composition_${_uuid.v4()}.jpg');
    try {
      final storage = ref.read(mediaStorageServiceProvider);
      final overlayPaths = await resolveTemplateOverlayPaths(
        storage: storage,
        eventId: event.id,
        template: template,
      );
      final result = await ref.read(templateCompositionServiceProvider).compose(
        template: template,
        photoPaths: _photos.map((photo) => photo.absolutePath).toList(),
        outputPath: tempPath,
        overlayAssetPaths: overlayPaths,
      );
      final bytes = await File(result.outputPath).readAsBytes();
      final stored = await ref.read(mediaStorageServiceProvider).writeSessionMediaAtomically(
        eventId: event.id,
        sessionId: sessionId,
        folder: SessionMediaFolder.finalOutput,
        fileName: 'composition_$sessionId.jpg',
        bytes: bytes,
      );
      final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      await ref.read(studioDatabaseProvider).customStatement(
        'UPDATE sessions SET final_composition_path = ?, state = ?, completed_at = ?, updated_at = ? WHERE id = ?',
        [stored.relativePath, 'reviewing', now, now, sessionId],
      );
    } finally {
      final file = File(tempPath);
      if (await file.exists()) await file.delete();
      if (mounted) setState(() => _composing = false);
    }
  }

  Future<void> _finishSession() async {
    if (_sessionPersisted && _sessionId != null) {
      final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      await ref.read(studioDatabaseProvider).customStatement(
        'UPDATE sessions SET state = ?, completed_at = ?, updated_at = ? WHERE id = ?',
        ['completed', now, now, _sessionId],
      );
    }
    if (!mounted) return;
    setState(() {
      _photos.clear();
      _captureIds.clear();
      _sessionId = null;
      _sessionPersisted = false;
      _sessionTemplate = null;
      _retakesUsed = 0;
      _error = null;
    });
  }

  Future<void> _capture({bool isRetake = false}) async {
    final event = ref.read(eventControllerProvider).activeEvent;
    if (event == null || _capturing || _connecting || _selectedCamera == null) {
      return;
    }
    if (!isRetake && _photos.length >= event.settings.photosPerSession) return;
    if (isRetake &&
        (!event.settings.allowRetakes ||
            _retakesUsed >= event.settings.maxRetakes ||
            _photos.isEmpty)) {
      return;
    }

    setState(() {
      _capturing = true;
      _error = null;
    });
    try {
      for (var seconds = event.settings.countdownSeconds; seconds > 0; seconds--) {
        if (!mounted) return;
        setState(() => _countdown = seconds);
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (!mounted) return;
      setState(() => _countdown = 0);

      _sessionId ??= _uuid.v4();
      await _ensureSession(event);
      final tempPath = p.join(
        Directory.systemTemp.path,
        'ibs_${_uuid.v4()}.jpg',
      );
      try {
        await _driver.capturePhoto(outputPath: tempPath);
        final bytes = await File(tempPath).readAsBytes();
        final sequence = isRetake ? _photos.length - 1 : _photos.length;
        final fileName = ref.read(mediaStorageServiceProvider).generateUniqueFilename(
              prefix: 'photo_${sequence + 1}',
              extension: 'jpg',
            );
        final stored = await ref
            .read(mediaStorageServiceProvider)
            .writeSessionMediaAtomically(
              eventId: event.id,
              sessionId: _sessionId!,
              folder: SessionMediaFolder.original,
              fileName: fileName,
              bytes: bytes,
            );
        final captureId = _uuid.v4();
        final db = ref.read(studioDatabaseProvider);
        final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        final previewSize = _driver.previewController?.value.previewSize;
        if (isRetake) {
          final oldId = _captureIds.removeLast();
          await db.customStatement(
            'UPDATE captures SET is_selected = 0, updated_at = ? WHERE id = ?',
            [now, oldId],
          );
          _photos.removeLast();
          _retakesUsed++;
        }
        await db.customStatement(
          'INSERT INTO captures (id, session_id, event_id, sequence_index, media_type, original_path, edited_path, edit_recipe_json, is_selected, is_retaken, width_px, height_px, byte_size, checksum_sha256, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?, ?, NULL, NULL, 1, ?, ?, ?, ?, ?, ?, ?)',
          [
            captureId,
            _sessionId,
            event.id,
            sequence,
            'photo',
            stored.relativePath,
            isRetake ? 1 : 0,
            previewSize?.width.round() ?? 0,
            previewSize?.height.round() ?? 0,
            stored.byteSize,
            stored.sha256Checksum,
            now,
            now,
          ],
        );
        if (!mounted) return;
        setState(() {
          _photos.add(stored);
          _captureIds.add(captureId);
        });
        if (_photos.length >= event.settings.photosPerSession) {
          await _composeSession(event);
          await db.customStatement(
            'UPDATE sessions SET state = ?, completed_at = ?, updated_at = ? WHERE id = ?',
            ['reviewing', now, now, _sessionId],
          );
        }
      } finally {
        final temp = File(tempPath);
        if (await temp.exists()) await temp.delete();
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _countdown = 0;
          _capturing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = ref.watch(eventControllerProvider).activeEvent;
    final cameraController = _driver.previewController;
    final target = event?.settings.photosPerSession ?? 0;
    final ready = cameraController?.value.isInitialized == true;

    return Scaffold(
      backgroundColor: AppColors.charcoalInk,
      appBar: AppBar(
        backgroundColor: AppColors.charcoalInk,
        foregroundColor: Colors.white,
        title: Text(event == null ? 'Photo Capture' : 'Capture • ${event.name}'),
        actions: [
          IconButton(
            tooltip: 'Switch built-in camera',
            onPressed: _switchCamera,
            icon: const Icon(Icons.cameraswitch_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: event == null
            ? const Center(
                child: Text(
                  'Select an active event before starting a capture session.',
                  style: TextStyle(color: Colors.white),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 4 / 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (ready)
                                CameraPreview(cameraController!)
                              else
                                ColoredBox(
                                  color: Colors.black,
                                  child: Center(
                                    child: _connecting
                                        ? const CircularProgressIndicator()
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.no_photography_outlined,
                                                color: Colors.white54,
                                                size: 64,
                                              ),
                                              const SizedBox(height: AppSpacing.md),
                                              OutlinedButton.icon(
                                                onPressed: _connecting ? null : () => _connectCamera(preferred: _selectedCamera),
                                                icon: const Icon(Icons.refresh),
                                                label: const Text('Connect Camera'),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              if (_countdown > 0)
                                ColoredBox(
                                  color: Colors.black45,
                                  child: Center(
                                    child: Text(
                                      '$_countdown',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 112,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_error != null)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(AppSpacing.md),
                                    color: Colors.red.shade900.withValues(alpha: .9),
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(color: Colors.white),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      children: [
                        Text(
                          _photos.length >= target ? 'Your photo set is ready!' : 'Look at the camera and get ready to pose',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_photos.length} / $target photos',
                              style: const TextStyle(color: Colors.white),
                            ),
                            Text(
                              _selectedCamera?.displayName ?? 'Camera not connected',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        LinearProgressIndicator(
                          value: target == 0 ? 0 : _photos.length / target,
                          minHeight: 5,
                        ),
                        if (_composing) ...[
                          const SizedBox(height: AppSpacing.sm),
                          const Text('Creating print-ready composition…', style: TextStyle(color: Colors.white70)),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            if (_photos.isNotEmpty &&
                                event.settings.allowRetakes &&
                                _retakesUsed < event.settings.maxRetakes)
                              OutlinedButton.icon(
                                onPressed: _capturing ? null : () => _capture(isRetake: true),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retake Last'),
                              ),
                            const SizedBox(width: AppSpacing.md),
                            if (_photos.length >= target)
                              OutlinedButton.icon(
                                onPressed: _capturing ? null : _finishSession,
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Finish & New Session'),
                              ),
                            const SizedBox(width: AppSpacing.md),
                            FilledButton.icon(
                              onPressed: !ready ||
                                      _capturing ||
                                      _composing ||
                                      _photos.length >= target
                                  ? null
                                  : () => _capture(),
                              icon: const Icon(Icons.camera_alt),
                              label: Text(
                                _photos.length >= target
                                    ? 'Capture Complete'
                                    : _capturing
                                        ? 'Capturing…'
                                        : 'Take Photo',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _photos.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: AppSpacing.xs),
                            itemBuilder: (context, index) => ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                File(_photos[index].absolutePath),
                                width: 76,
                                height: 76,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
