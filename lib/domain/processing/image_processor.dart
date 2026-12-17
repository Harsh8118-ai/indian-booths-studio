/// Non-destructive image editing parameters stored separately from originals.
class EditRecipe {
  const EditRecipe({
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.skinSmoothing = 0.0,
    this.filterId,
  });

  final double brightness;
  final double contrast;
  final double saturation;
  final double skinSmoothing;
  final String? filterId;
}

abstract interface class ImageProcessor {
  Future<String> applyRecipe({
    required String originalFilePath,
    required String outputFilePath,
    required EditRecipe recipe,
  });
}

/// Future AI transformation contract (explicitly disabled in Version 1).
abstract interface class AiTransformProvider {
  bool get isAvailable;
  Future<String> transform({
    required String sourceFilePath,
    required String themeId,
    required String outputFilePath,
  });
}
