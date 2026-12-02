import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'slicer_engine.dart';

/// Shared JSON C ABI; all native workspace work stays off the Flutter isolate.
class WorkspaceEngine {
  final String entry;
  const WorkspaceEngine({this.entry = 'bs_workspace'});
  Future<Map<String, dynamic>> call(Map<String, Object?> request) =>
      _dispatch(jsonEncode(request), entry);
}

Future<Map<String, dynamic>> _dispatch(String request, String entry) =>
    Isolate.run(() {
      final library = NativeBindings().library;
      final call = library
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<Utf8>),
            Pointer<Utf8> Function(Pointer<Utf8>)
          >(entry);
      final input = request.toNativeUtf8();
      try {
        final response =
            jsonDecode(call(input).toDartString()) as Map<String, dynamic>;
        if (response['error'] != null) {
          throw StateError(response['error'] as String);
        }
        return response['result'] as Map<String, dynamic>;
      } finally {
        calloc.free(input);
      }
    });
