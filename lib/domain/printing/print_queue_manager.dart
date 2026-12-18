import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../core/storage/media_storage_service.dart';
import '../../data/database/studio_database.dart' show StudioDatabase;
import '../events/event_models.dart';
import 'printer_adapter.dart';

/// Durable event-scoped print queue backed by Drift's PrintJobs table.
class PrintQueueManager {
  PrintQueueManager({required StudioDatabase database, required MediaStorageService storage, required PrinterAdapter adapter, Uuid? uuid}) : _database = database, _storage = storage, _adapter = adapter, _uuid = uuid ?? const Uuid();
  final StudioDatabase _database;
  final MediaStorageService _storage;
  final PrinterAdapter _adapter;
  final Uuid _uuid;

  Future<List<PrintJob>> jobsForEvent(String eventId) async {
    final rows = await _database.customSelect('SELECT * FROM print_jobs WHERE event_id = ? ORDER BY created_at DESC', variables: [Variable.withString(eventId)]).get();
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<PrintJob> enqueue({required String eventId, required String sessionId, required String relativeFilePath, required PrintFormat format, required int copies, required PrintApprovalMode approvalMode}) async {
    if (copies < 1 || copies > 10) throw ArgumentError.value(copies, 'copies', 'Must be between 1 and 10.');
    final file = await _storage.resolveScopedFile(eventId: eventId, relativePath: relativeFilePath);
    if (!await file.exists()) throw FileSystemException('Print source image does not exist', file.path);
    final digest = sha256.convert(utf8.encode(relativeFilePath)).toString();
    final key = eventId + ':' + sessionId + ':' + digest;
    final existing = await _database.customSelect('SELECT * FROM print_jobs WHERE idempotency_key = ? LIMIT 1', variables: [Variable.withString(key)]).get();
    if (existing.isNotEmpty) return _fromRow(existing.first);
    final now = DateTime.now().toUtc();
    final job = PrintJob(id: _uuid.v4(), eventId: eventId, sessionId: sessionId, idempotencyKey: key, sourceFilePath: relativeFilePath, format: format, copies: copies, status: approvalMode == PrintApprovalMode.guest ? PrintJobStatus.awaitingApproval : PrintJobStatus.pending, createdAt: now, updatedAt: now);
    await _insert(job);
    return job;
  }

  Future<PrintJob> createReprint(String originalJobId, {int? copies}) async {
    final original = await _getJob(originalJobId);
    if (![PrintJobStatus.completed, PrintJobStatus.needsVerification, PrintJobStatus.failed].contains(original.status)) throw StateError('Only completed, failed, or verification-required jobs can be reprinted.');
    final count = copies ?? original.copies;
    if (count < 1 || count > 10) throw ArgumentError.value(count, 'copies', 'Must be between 1 and 10.');
    final now = DateTime.now().toUtc();
    final job = PrintJob(id: _uuid.v4(), eventId: original.eventId, sessionId: original.sessionId, idempotencyKey: 'reprint:' + _uuid.v4(), sourceFilePath: original.sourceFilePath, format: original.format, copies: count, status: PrintJobStatus.pending, createdAt: now, updatedAt: now, isReprint: true);
    await _insert(job); return job;
  }

  Future<void> approve(String jobId) async { final job = await _getJob(jobId); if (job.status != PrintJobStatus.awaitingApproval) throw StateError('This print job is not waiting for approval.'); await _setStatus(jobId, PrintJobStatus.pending); }
  Future<void> cancel(String jobId) async { final job = await _getJob(jobId); if (![PrintJobStatus.awaitingApproval, PrintJobStatus.pending, PrintJobStatus.failed].contains(job.status)) throw StateError('This print job can no longer be cancelled.'); await _setStatus(jobId, PrintJobStatus.cancelled); }
  Future<void> retry(String jobId) async { final job = await _getJob(jobId); if (job.status != PrintJobStatus.failed) throw StateError('Only failed jobs can be retried.'); await _database.customStatement('UPDATE print_jobs SET status = ?, error_message = NULL, status_detail = ?, updated_at = ? WHERE id = ?', [PrintJobStatus.pending.name, 'Manually queued for retry.', DateTime.now().toUtc().millisecondsSinceEpoch, jobId]); }

  Future<PrintJob?> processNext() async {
    final rows = await _database.customSelect('SELECT id FROM print_jobs WHERE status = ? ORDER BY created_at ASC LIMIT 1', variables: [Variable.withString(PrintJobStatus.pending.name)]).get();
    if (rows.isEmpty) return null;
    final id = rows.first.read<String>('id');
    final changed = await _database.customUpdate('UPDATE print_jobs SET status = ?, updated_at = ? WHERE id = ? AND status = ?', variables: [Variable.withString(PrintJobStatus.processing.name), Variable.withInt(DateTime.now().toUtc().millisecondsSinceEpoch), Variable.withString(id), Variable.withString(PrintJobStatus.pending.name)], updates: {_database.printJobs});
    if (changed == 0) return null;
    final job = await _getJob(id);
    try {
      final file = await _storage.resolveScopedFile(eventId: job.eventId, relativePath: job.sourceFilePath);
      if (!await file.exists()) throw FileSystemException('Print source image is missing', file.path);
      final result = await _adapter.submitPrintJob(PrintJob(id: job.id, eventId: job.eventId, sessionId: job.sessionId, idempotencyKey: job.idempotencyKey, sourceFilePath: file.path, format: job.format, copies: job.copies, status: PrintJobStatus.printing, createdAt: job.createdAt, updatedAt: DateTime.now().toUtc(), retryCount: job.retryCount, isReprint: job.isReprint));
      await _setStatus(id, result);
    } catch (error) {
      await _database.customStatement('UPDATE print_jobs SET status = ?, retry_count = retry_count + 1, error_message = ?, status_detail = ?, updated_at = ? WHERE id = ?', [PrintJobStatus.failed.name, error.toString(), 'Submission failed. Review the error before retrying.', DateTime.now().toUtc().millisecondsSinceEpoch, id]);
    }
    return _getJob(id);
  }

  Future<PrintJob> _getJob(String id) async { final rows = await _database.customSelect('SELECT * FROM print_jobs WHERE id = ? LIMIT 1', variables: [Variable.withString(id)]).get(); if (rows.isEmpty) throw StateError('Print job not found: ' + id); return _fromRow(rows.first); }
  Future<void> _insert(PrintJob job) async { await _database.customStatement('INSERT INTO print_jobs (id, event_id, session_id, idempotency_key, source_file_path, print_format, copies, status, status_detail, retry_count, error_message, is_reprint, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', [job.id, job.eventId, job.sessionId, job.idempotencyKey, job.sourceFilePath, job.format.name, job.copies, job.status.name, job.statusDetail, job.retryCount, job.errorMessage, job.isReprint ? 1 : 0, job.createdAt.millisecondsSinceEpoch, job.updatedAt.millisecondsSinceEpoch]); }
  Future<void> _setStatus(String id, PrintJobStatus status) async { final now = DateTime.now().toUtc().millisecondsSinceEpoch; await _database.customStatement('UPDATE print_jobs SET status = ?, updated_at = ?, completed_at = CASE WHEN ? IN (?, ?) THEN ? ELSE completed_at END WHERE id = ?', [status.name, now, status.name, PrintJobStatus.completed.name, PrintJobStatus.cancelled.name, now, id]); }
  PrintJob _fromRow(QueryRow row) {
    final format = PrintFormat.values.firstWhere((v) => v.name == row.read<String>('print_format'), orElse: () => PrintFormat.standard4x6);
    final status = PrintJobStatus.values.firstWhere((v) => v.name == row.read<String>('status'), orElse: () => PrintJobStatus.failed);
    return PrintJob(id: row.read<String>('id'), eventId: row.read<String>('event_id'), sessionId: row.read<String>('session_id'), idempotencyKey: row.read<String>('idempotency_key'), sourceFilePath: row.read<String>('source_file_path'), format: format, copies: row.read<int>('copies'), status: status, createdAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at'), isUtc: true), updatedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('updated_at'), isUtc: true), retryCount: row.read<int>('retry_count'), statusDetail: row.readNullable<String>('status_detail'), errorMessage: row.readNullable<String>('error_message'), isReprint: row.read<bool>('is_reprint'));
  }
}