import 'dart:convert';

import 'package:drift/drift.dart';

import '../../data/database/studio_database.dart';
import '../../domain/events/event_models.dart';
import '../../domain/templates/template_models.dart';
import '../../domain/templates/template_repository.dart';

class DriftTemplateRepository implements TemplateRepository {
  const DriftTemplateRepository(this._database);

  final StudioDatabase _database;

  @override
  Future<List<TemplateDefinition>> listForEvent(String eventId) async {
    final rows = await (_database.select(_database.templates)
          ..where((row) => row.eventId.equals(eventId) | row.eventId.isNull())
          ..orderBy([(row) => OrderingTerm.asc(row.name)]))
        .get();
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> saveForEvent(String eventId, TemplateDefinition template) async {
    final now = DateTime.now().toUtc();
    final slots = jsonEncode(template.photoSlots.map((slot) => {
      'slotIndex': slot.slotIndex,
      'xPx': slot.xPx,
      'yPx': slot.yPx,
      'widthPx': slot.widthPx,
      'heightPx': slot.heightPx,
      'rotationDegrees': slot.rotationDegrees,
      'fitMode': slot.fitMode.name,
    }).toList());
    await _database.into(_database.templates).insertOnConflictUpdate(
      TemplatesCompanion.insert(
        id: template.id,
        eventId: Value(eventId),
        name: template.name,
        sourceType: template.isBuiltin ? 'builtin' : 'custom',
        printFormat: template.printFormat.name,
        canvasWidthPx: template.canvasWidthPx,
        canvasHeightPx: template.canvasHeightPx,
        dpi: Value(template.dpi),
        slotsJson: slots,
        isActive: const Value(false),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<void> setActive(String eventId, String templateId) async {
    await _database.transaction(() async {
      final matches = await (_database.select(_database.templates)
            ..where((row) => row.id.equals(templateId) & row.eventId.equals(eventId)))
          .getSingleOrNull();
      if (matches == null) {
        throw StateError('Template does not belong to the selected event.');
      }
      await (_database.update(_database.templates)
            ..where((row) => row.eventId.equals(eventId)))
          .write(const TemplatesCompanion(isActive: Value(false)));
      await (_database.update(_database.templates)
            ..where((row) => row.id.equals(templateId) & row.eventId.equals(eventId)))
          .write(TemplatesCompanion(isActive: const Value(true), updatedAt: Value(DateTime.now().toUtc())));
    });
  }

  @override
  Future<String?> activeTemplateId(String eventId) async {
    final row = await (_database.select(_database.templates)
          ..where((template) => template.eventId.equals(eventId) & template.isActive.equals(true))
          ..limit(1))
        .getSingleOrNull();
    return row?.id;
  }

  TemplateDefinition _fromRow(Template row) {
    final rawSlots = jsonDecode(row.slotsJson) as List<dynamic>;
    final slots = rawSlots.map((raw) {
      final map = raw as Map<String, dynamic>;
      return PhotoSlotSpec(
        slotIndex: map['slotIndex'] as int,
        xPx: map['xPx'] as int,
        yPx: map['yPx'] as int,
        widthPx: map['widthPx'] as int,
        heightPx: map['heightPx'] as int,
        rotationDegrees: (map['rotationDegrees'] as num).toDouble(),
        fitMode: PhotoSlotFitMode.values.firstWhere(
          (mode) => mode.name == map['fitMode'],
          orElse: () => PhotoSlotFitMode.cover,
        ),
      );
    }).toList(growable: false);
    final format = PrintFormat.values.firstWhere(
      (value) => value.name == row.printFormat,
      orElse: () => PrintFormat.standard4x6,
    );
    return TemplateDefinition(
      id: row.id,
      name: row.name,
      printFormat: format,
      canvasWidthPx: row.canvasWidthPx,
      canvasHeightPx: row.canvasHeightPx,
      dpi: row.dpi,
      photoSlots: slots,
      eventId: row.eventId,
      isBuiltin: row.sourceType == 'builtin',
    );
  }
}
