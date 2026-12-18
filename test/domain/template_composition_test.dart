import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:indian_booths_studio/domain/events/event_models.dart';
import 'package:indian_booths_studio/domain/processing/template_composition_service.dart';
import 'package:indian_booths_studio/domain/templates/template_catalog.dart';
import 'package:indian_booths_studio/domain/templates/template_geometry.dart';

void main() {
  group('TemplateCatalog', () {
    test('creates print-resolution 4x6 layouts for four photos', () {
      final template = TemplateCatalog.builtIns().single;
      expect(template.canvasWidthPx, 1200);
      expect(template.canvasHeightPx, 1800);
      expect(template.dpi, 300);
      expect(template.photoSlots, hasLength(4));
      TemplateGeometry.validate(template);
    });

    test('creates 2x6 strip layouts with requested shot count', () {
      final template = TemplateCatalog.builtIns(
        format: PrintFormat.strip2x6,
        photoCount: 3,
      ).single;
      expect(template.canvasWidthPx, 600);
      expect(template.canvasHeightPx, 1800);
      expect(template.photoSlots, hasLength(3));
      TemplateGeometry.validate(template);
    });

    test('rejects unsupported shot counts', () {
      expect(
        () => TemplateCatalog.builtIns(photoCount: 0),
        throwsArgumentError,
      );
      expect(
        () => TemplateCatalog.builtIns(photoCount: 9),
        throwsArgumentError,
      );
    });
  });

  group('TemplateCompositionService', () {
    test('composes source photos to exact print dimensions', () async {
      final directory = await Directory.systemTemp.createTemp('ibs-template-');
      addTearDown(() => directory.delete(recursive: true));
      final photo = img.Image(width: 400, height: 300);
      img.fill(photo, color: img.ColorRgb8(210, 80, 60));
      final sourcePath = '${directory.path}/source.png';
      await File(sourcePath).writeAsBytes(img.encodePng(photo));
      final outputPath = '${directory.path}/output.jpg';

      final result = await const TemplateCompositionService().compose(
        template: TemplateCatalog.builtIns(photoCount: 1).single,
        photoPaths: [sourcePath],
        outputPath: outputPath,
      );

      expect(await File(outputPath).exists(), isTrue);
      expect(result.widthPx, 1200);
      expect(result.heightPx, 1800);
      expect(result.byteSize, greaterThan(0));
    });

    test('rejects mismatched photo count', () async {
      final template = TemplateCatalog.builtIns(photoCount: 2).single;
      expect(
        () => const TemplateCompositionService().compose(
          template: template,
          photoPaths: const [],
          outputPath: 'unused.jpg',
        ),
        throwsArgumentError,
      );
    });
  });
}
