// lib/providers/migration_provider.dart
import 'dart:async';
import 'package:dbrosetta_ui/services/migration_ffi_service.dart';
import 'package:flutter/material.dart';

enum MigrationStatus { idle, running, success, failed }

class MigrationProvider with ChangeNotifier {
  // --- FIX: The service is a singleton or provided, but here we create it ---
  final MigrationFfiService _migrationService = MigrationFfiService();
  StreamSubscription<ProgressMessage>? _progressSubscription;

  // ... (User Inputs and State are the same) ...
  String _sourceDialect = 'SqlServer';
  String _destinationDialect = 'SQLite';
  final TextEditingController sourceConnController = TextEditingController(
    text:
        r'Server=MSI\SQLEXPRESS;Database=AdventureWorks2014;Trusted_Connection=True;TrustServerCertificate=True;',
  );
  final TextEditingController destConnController = TextEditingController(
    text: 'migrated_from_flutter.db',
  );
  MigrationStatus _status = MigrationStatus.idle;
  final List<String> _logMessages = [];

  // ... (Getters and Setters are the same) ...
  String get sourceDialect => _sourceDialect;
  String get destinationDialect => _destinationDialect;
  MigrationStatus get status => _status;
  List<String> get logMessages => List.unmodifiable(_logMessages);
  set destinationDialect(String value) {
    _destinationDialect = value;
    notifyListeners();
  }

  Future<void> startMigration() async {
    if (sourceConnController.text.isEmpty || destConnController.text.isEmpty) {
      _addLog("Error: Connection strings cannot be empty.");
      return;
    }

    _status = MigrationStatus.running;
    _logMessages.clear();
    _addLog("Starting migration...");
    notifyListeners();

    // --- FIX: Simplified stream listening ---
    await _progressSubscription?.cancel();
    _progressSubscription = _migrationService.progressStream.listen(
      _handleProgressMessage,
      onDone: () {
        _addLog("Migration service stream closed.");
        if (_status == MigrationStatus.running) _setSuccess();
      },
      onError: (error) {
        _addLog("FATAL ERROR: ${error.toString()}");
        _setFailure();
      },
    );

    _migrationService.startMigration(
      sourceDialect: _sourceDialect,

      sourceConnectionString: sourceConnController.text,
      destinationDialect: _destinationDialect,
      destinationConnectionString: destConnController.text,
    );
  }

  void _handleProgressMessage(ProgressMessage message) {
    if (message.type == 'finished') {
      if (!_logMessages.last.startsWith("FAIL:")) {
        _setSuccess();
      } else {
        _setFailure();
      }
      return;
    }

    if (message.type == 'log') {
      _addLog(message.payload as String);
    } else if (message.type == 'progress') {
      final payload = message.payload as Map;
      final logLine =
          "  -> Migrating ${payload['table']}: ${payload['rows']} rows transferred...";
      _updateProgressLog(logLine);
    }
  }

  // ... (addLog, updateProgressLog, setSuccess, setFailure are mostly the same) ...
  void _addLog(String message) {
    if (message.startsWith("FAIL:")) _setFailure();
    if (message.contains("✅")) _setSuccess();
    _logMessages.add(message);
    notifyListeners();
  }

  void _updateProgressLog(String logLine) {
    final tableName = logLine.split(':')[0].split('-> Migrating').last.trim();
    final existingIndex = _logMessages.lastIndexWhere(
      (msg) => msg.contains("-> Migrating $tableName:"),
    );

    if (existingIndex != -1) {
      _logMessages[existingIndex] = logLine;
    } else {
      _logMessages.add(logLine);
    }
    notifyListeners();
  }

  void _setSuccess() {
    if (_status != MigrationStatus.success) {
      _status = MigrationStatus.success;
      notifyListeners();
    }
  }

  void _setFailure() {
    if (_status != MigrationStatus.failed) {
      _status = MigrationStatus.failed;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _progressSubscription?.cancel();
    _migrationService.dispose();
    sourceConnController.dispose();
    destConnController.dispose();
    super.dispose();
  }
}
