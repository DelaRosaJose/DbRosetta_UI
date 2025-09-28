// lib/services/api_client.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:signalr_core/signalr_core.dart';

class ApiClient {
  final String apiUrl;
  HubConnection? _hubConnection;

  ApiClient({required this.apiUrl});

  Future<void> startMigration({
    required String sourceDialect,
    required String sourceConnectionString,
    required String destinationDialect,
    required String destinationConnectionString,
  }) async {
    final url = Uri.parse('$apiUrl/api/migration/start');
    final headers = {"Content-Type": "application/json"};
    final body = json.encode({
      'sourceDialect': sourceDialect,
      'sourceConnectionString': sourceConnectionString,
      'destinationDialect': destinationDialect,
      'destinationConnectionString': destinationConnectionString,
    });

    final response = await http.post(url, headers: headers, body: body);

    if (response.statusCode != 202) {
      throw Exception('Failed to start migration: ${response.body}');
    }
  }

  Future<void> connectToSignalR({
    required Function(String) onLog,
    required Function(String) onWarning,
    required Function(String, int) onProgress,
    required Function(String) onSuccess,
    required Function(String) onFailure,
  }) async {
    final hubUrl = '$apiUrl/migrationHub';
    _hubConnection = HubConnectionBuilder().withUrl(hubUrl).build();

    _hubConnection?.on(
      'ReceiveLog',
      (message) => onLog(message![0].toString()),
    );
    _hubConnection?.on(
      'ReceiveWarning',
      (message) => onWarning(message![0].toString()),
    );
    _hubConnection?.on('ReceiveProgress', (data) {
      final progressData = data![0] as Map<String, dynamic>;
      onProgress(progressData['tableName'], progressData['rows']);
    });
    _hubConnection?.on(
      'MigrationSuccess',
      (message) => onSuccess(message![0].toString()),
    );
    _hubConnection?.on('MigrationFailed', (data) {
      final errorData = data![0] as Map<String, dynamic>;
      onFailure(errorData['errorMessage']);
    });

    await _hubConnection?.start();
    print('SignalR connection established.');
  }

  void disconnectFromSignalR() {
    _hubConnection?.stop();
    print('SignalR connection stopped.');
  }
}
