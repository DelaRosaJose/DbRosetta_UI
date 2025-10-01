// lib/services/native_bridge.dart
import 'dart:ffi';
import 'package:ffi/ffi.dart';

// These are the C-style signatures that C# will see.
// Dart's 'int' correctly maps to a native 32-bit integer.
typedef LogCallbackNative = Void Function(Pointer<Utf8> message);
typedef ProgressCallbackNative =
    Void Function(Pointer<Utf8> tableName, Int32 rows);

// These are the Dart function types we will use in our app.
typedef LogCallback = void Function(Pointer<Utf8> message);
typedef ProgressCallback = void Function(Pointer<Utf8> tableName, int rows);

typedef FinishedCallbackNative = Void Function(); // <-- Add this
typedef FinishedCallback = void Function();

// This defines the signature of the exported C# function.
typedef StartMigrationFunc =
    Void Function(
      Pointer<Utf8> requestJson,
      Pointer<NativeFunction<LogCallbackNative>> onLog,
      Pointer<NativeFunction<ProgressCallbackNative>> onProgress,
      Pointer<NativeFunction<FinishedCallbackNative>> onFinished,
    );
typedef StartMigration =
    void Function(
      Pointer<Utf8> requestJson,
      Pointer<NativeFunction<LogCallbackNative>> onLog,
      Pointer<NativeFunction<ProgressCallbackNative>> onProgress,
      Pointer<NativeFunction<FinishedCallbackNative>> onFinished,
    );

class NativeBridge {
  late final StartMigration _startMigration;

  NativeBridge() {
    // This path must be relative to your Flutter executable in the final build.
    final libraryPath =
        'E:\\DbRosetta\\DbRosetta.Native\\bin\\Release\\net8.0\\win-x64\\publish\\DbRosetta.Native.dll';
    final dylib = DynamicLibrary.open(libraryPath);

    _startMigration =
        dylib
            .lookup<NativeFunction<StartMigrationFunc>>('start_migration')
            .asFunction();
  }

  void startMigration({
    required String requestJson,
    required Pointer<NativeFunction<LogCallbackNative>> onLog,
    required Pointer<NativeFunction<ProgressCallbackNative>> onProgress,
    required Pointer<NativeFunction<FinishedCallbackNative>> onFinished,
  }) {
    final requestJsonPtr = requestJson.toNativeUtf8();
    _startMigration(requestJsonPtr, onLog, onProgress, onFinished);
    // CRITICAL FIX: Do NOT free the pointer here. The C# code needs it.
    // The C# Task.Run() executes asynchronously. If you free the memory
    // immediately, C# will read garbage data.
    // Since this is a short-lived command, the small memory leak is acceptable.
    // For long-running apps, a more complex memory management strategy
    // would be needed (e.g., a callback from C# to Dart to free the memory).
    // malloc.free(requestJsonPtr); // <-- DO NOT DO THIS
  }
}
