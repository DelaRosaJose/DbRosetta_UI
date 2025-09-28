// lib/providers/migration_provider.dart
import 'package:dbrosetta_ui/services/api_client.dart';
import 'package:flutter/material.dart';

// Enum remains the same
enum MigrationStatus { idle, running, success, failed }

class MigrationProvider with ChangeNotifier {
  final ApiClient apiClient; // <-- The provider now requires an ApiClient

  MigrationProvider({required this.apiClient}); // <-- Updated constructor

  // --- User Inputs (remain the same) ---
  String _sourceDialect = 'SqlServer';
  String _destinationDialect = 'PostgreSql';
  final TextEditingController sourceConnController = TextEditingController();
  final TextEditingController destConnController = TextEditingController();

  // --- State Properties (remain the same) ---
  MigrationStatus _status = MigrationStatus.idle;
  final List<String> _logMessages = [];

  // --- Getters (remain the same) ---
  String get sourceDialect => _sourceDialect;
  String get destinationDialect => _destinationDialect;
  MigrationStatus get status => _status;
  List<String> get logMessages => List.unmodifiable(_logMessages);

  // --- Setters (remain the same) ---
  set destinationDialect(String value) {
    _destinationDialect = value;
    notifyListeners();
  }

  // --- Public Methods (Actions) ---
  Future<void> startMigration() async {
    if (sourceConnController.text.isEmpty || destConnController.text.isEmpty) {
      addLog("Error: Connection strings cannot be empty.");
      return;
    }

    _status = MigrationStatus.running;
    _logMessages.clear();
    addLog("Starting migration...");
    notifyListeners();

    try {
      // 1. Connect to SignalR to listen for updates
      await apiClient.connectToSignalR(
        onLog: (message) => addLog(message),
        onWarning: (message) => addLog(message),
        onProgress: (tableName, rows) => _updateProgressLog(tableName, rows),
        onSuccess: (message) {
          addLog(message);
          setSuccess();
          apiClient.disconnectFromSignalR();
        },
        onFailure: (errorMessage) {
          addLog(errorMessage);
          setFailure();
          apiClient.disconnectFromSignalR();
        },
      );

      // 2. Start the migration via the HTTP POST request
      await apiClient.startMigration(
        sourceDialect: _sourceDialect,
        sourceConnectionString: sourceConnController.text,
        destinationDialect: _destinationDialect,
        destinationConnectionString: destConnController.text,
      );
    } catch (e) {
      addLog('FATAL ERROR: ${e.toString()}');
      setFailure();
      apiClient.disconnectFromSignalR();
    }
  }

  // --- Helper methods ---
  void addLog(String message) {
    _logMessages.add(message);
    notifyListeners();
  }

  // Find the last progress update for a table and replace it, or add a new one.
  void _updateProgressLog(String tableName, int rows) {
    final logLine = "  -> Migrating $tableName: $rows rows transferred...";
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

  void setSuccess() {
    _status = MigrationStatus.success;
    notifyListeners();
  }

  void setFailure() {
    _status = MigrationStatus.failed;
    notifyListeners();
  }
}
