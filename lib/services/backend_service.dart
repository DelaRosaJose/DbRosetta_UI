// lib/services/backend_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class BackendService {
  Process? _process;
  final Completer<String> _apiUrlCompleter = Completer<String>();

  Future<String> get apiUrl => _apiUrlCompleter.future;

  Future<void> start() async {
    String finalPath;
    if (Platform.isWindows) {
      finalPath =
          kDebugMode
              ? 'E:\\DbRosetta\\DbRosetta.Api\\bin\\Release\\net8.0\\win-x64\\publish\\DbRosetta.Api.exe'
              : 'backend\\DbRosetta.Api.exe';
    } else {
      throw Exception('Unsupported platform');
    }

    print('Attempting to start backend process from: $finalPath');
    _process = await Process.start(finalPath, []);

    _process?.stdout.transform(utf8.decoder).listen((logLine) {
      print('BACKEND LOG: $logLine');

      // --- THIS IS THE DEFINITIVE FIX ---
      // Use a regular expression to reliably find and extract the URL.
      // This pattern looks for "http://localhost:" followed by digits.
      final urlRegex = RegExp(r'(https?://localhost:\d+)');
      final match = urlRegex.firstMatch(logLine);

      if (match != null) {
        // The first group (group 0) is the full matched string
        final url = match.group(0)!;
        if (!_apiUrlCompleter.isCompleted) {
          print('✅ Backend URL found with Regex: $url');
          _apiUrlCompleter.complete(url);
        }
      }
    });

    _process?.stderr.transform(utf8.decoder).listen((errorLine) {
      print('BACKEND ERROR: $errorLine');
      if (!_apiUrlCompleter.isCompleted) {
        _apiUrlCompleter.completeError(Exception(errorLine));
      }
    });

    try {
      await apiUrl.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      stop();
      throw Exception(
        'Backend process failed to report its listening URL within 15 seconds.',
      );
    }
  }

  void stop() {
    _process?.kill();
    print('Backend process stopped.');
  }
}
