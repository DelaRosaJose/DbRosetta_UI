import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ffi';
import 'package:ffi/ffi.dart';
import 'package:dbrosetta_ui/services/native_bridge.dart';

// --- MESSAGE CLASSES (no change) ---
class IsolateRunRequest {
  final String requestJson;
  IsolateRunRequest(this.requestJson);
}

class ProgressMessage {
  final String type;
  final dynamic payload;
  ProgressMessage(this.type, this.payload);
}

// --- FFI CALLBACKS & ISOLATE-LEVEL STATE ---
@pragma('vm:entry-point')
SendPort? _sendPort;

// FIX: These must be top-level to be accessible by the top-level cleanup handler.
@pragma('vm:entry-point')
NativeCallable<LogCallbackNative>? _logCallable;
@pragma('vm:entry-point')
NativeCallable<ProgressCallbackNative>? _progressCallable;
@pragma('vm:entry-point')
NativeCallable<FinishedCallbackNative>? _finishedCallable;

@pragma('vm:entry-point')
void _logHandler(Pointer<Utf8> messagePtr) {
  _sendPort?.send(ProgressMessage('log', messagePtr.toDartString()));
}

@pragma('vm:entry-point')
void _progressHandler(Pointer<Utf8> tableNamePtr, int rows) {
  _sendPort?.send(
    ProgressMessage('progress', {
      'table': tableNamePtr.toDartString(),
      'rows': rows,
    }),
  );
}

// FIX: Create a new top-level handler that sends the message AND cleans up resources.
// This function has the correct signature: void Function()
@pragma('vm:entry-point')
void _finalizerHandler() {
  // 1. Send the original 'finished' message to the UI.
  _sendPort?.send(ProgressMessage('finished', null));

  // 2. Close all NativeCallables to prevent resource leaks.
  _logCallable?.close();
  _progressCallable?.close();
  _finishedCallable?.close();

  // 3. Null them out as good practice.
  _logCallable = null;
  _progressCallable = null;
  _finishedCallable = null;
}

// --- ISOLATE ENTRY POINT ---
@pragma('vm:entry-point')
void _migrationIsolateEntry(SendPort mainHandshakePort) {
  final isolateCommandPort = ReceivePort();
  mainHandshakePort.send(isolateCommandPort.sendPort);

  final bridge = NativeBridge();

  isolateCommandPort.listen((message) {
    if (message is SendPort) {
      // This is the data port from the main isolate.
      _sendPort = message;
    } else if (message is IsolateRunRequest) {
      // Ensure we're not starting a new migration while one is running.
      if (_logCallable != null) {
        _sendPort?.send(
          ProgressMessage('log', 'FAIL: A migration is already in progress.'),
        );
        return;
      }

      // FIX: Assign the NativeCallables to the top-level variables.
      _logCallable = NativeCallable<LogCallbackNative>.listener(_logHandler);
      _progressCallable = NativeCallable<ProgressCallbackNative>.listener(
        _progressHandler,
      );
      _finishedCallable = NativeCallable<FinishedCallbackNative>.listener(
        _finalizerHandler,
      );

      try {
        bridge.startMigration(
          requestJson: message.requestJson,
          onLog: _logCallable!.nativeFunction,
          onProgress: _progressCallable!.nativeFunction,
          onFinished: _finishedCallable!.nativeFunction,
        );
      } catch (e) {
        _sendPort?.send(
          ProgressMessage('log', 'FAIL (isolate): ${e.toString()}'),
        );
        // If startMigration throws an exception, we must manually trigger cleanup.
        _finalizerHandler();
      }
    }
  });
}

// --- SERVICE CLASS (UI FACING - no change) ---
class MigrationFfiService {
  Isolate? _isolate;
  SendPort? _isolateSendPort;
  final _controller = StreamController<ProgressMessage>.broadcast();

  Stream<ProgressMessage> get progressStream => _controller.stream;

  MigrationFfiService() {
    _init();
  }

  Future<void> _init() async {
    if (_isolate != null) return;

    final handshakePort = ReceivePort();
    _isolate = await Isolate.spawn(
      _migrationIsolateEntry,
      handshakePort.sendPort,
    );

    _isolateSendPort = await handshakePort.first;

    final dataPort = ReceivePort();
    _isolateSendPort!.send(dataPort.sendPort);

    dataPort.listen((message) {
      if (message is ProgressMessage) {
        _controller.add(message);
      }
    });
  }

  void startMigration({
    required String sourceDialect,
    required String sourceConnectionString,
    required String destinationDialect,
    required String destinationConnectionString,
  }) {
    if (_isolateSendPort == null) {
      _controller.add(
        ProgressMessage('log', 'FAIL: Migration service not ready.'),
      );
      return;
    }
    final requestJson = json.encode({
      'sourceDialect': sourceDialect,
      'sourceConnectionString': sourceConnectionString,
      'destinationDialect': destinationDialect,
      'destinationConnectionString': destinationConnectionString,
    });
    _isolateSendPort!.send(IsolateRunRequest(requestJson));
  }

  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _controller.close();
  }
}
