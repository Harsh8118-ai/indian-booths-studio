import '../events/event_models.dart';

enum PhotoSlotFitMode { cover, contain }

class PhotoSlotSpec {
  const PhotoSlotSpec({
    required this.slotIndex,
    required this.xPx,
    required this.yPx,
    required this.widthPx,
    required this.heightPx,
    this.rotationDegrees = 0,
    this.fitMode = PhotoSlotFitMode.cover,
  });

  final int slotIndex;
  final int xPx;
  final int yPx;
  final int widthPx;
  final int heightPx;
  final double rotationDegrees;
  final PhotoSlotFitMode fitMode;
}

class TemplateDefinition {
  const TemplateDefinition({
    required this.id,
    required this.name,
    required this.printFormat,
    required this.canvasWidthPx,
    required this.canvasHeightPx,
    required this.photoSlots,
    this.dpi = 300,
    this.eventId,
    this.backgroundAssetPath,
    this.overlayAssetPath,
    this.isBuiltin = true,
  });

  final String id;
  final String name;
  final PrintFormat printFormat;
  final int canvasWidthPx;
  final int canvasHeightPx;
  final int dpi;
  final List<PhotoSlotSpec> photoSlots;
  final String? eventId;
  final String? backgroundAssetPath;
  final String? overlayAssetPath;
  final bool isBuiltin;
}
