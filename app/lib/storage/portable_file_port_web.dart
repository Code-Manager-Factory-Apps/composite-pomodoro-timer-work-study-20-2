import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'portable_data.dart';
import 'storage_models.dart';

PortableFilePort createPlatformPortableFilePort() => BrowserPortableFilePort();

/// Browser implementation of [PortableFilePort] using Blob download and
/// `<input type="file">` selection via `dart:js_interop`.
class BrowserPortableFilePort implements PortableFilePort {
  @override
  Future<PortableExportResult> shareOrDownloadJson({
    required String filename,
    required String jsonContent,
  }) async {
    final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final bytes = utf8.encode(jsonContent);

    final blobParts = [jsonContent.toJS].toJS;
    final blobOptions = JSObject()..setProperty('type'.toJS, 'application/json'.toJS);
    final blobCtor = globalContext.getProperty<JSFunction>('Blob'.toJS);
    final blob = blobCtor.callAsConstructor<JSObject>(blobParts, blobOptions);

    final urlObj = globalContext.getProperty<JSObject>('URL'.toJS);
    final objectUrl = urlObj.callMethod<JSString>('createObjectURL'.toJS, blob);

    final document = globalContext.getProperty<JSObject>('document'.toJS);
    final anchor = document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    anchor.setProperty('href'.toJS, objectUrl);
    anchor.setProperty('download'.toJS, safeName.toJS);
    anchor.callMethod<JSAny?>('click'.toJS);
    urlObj.callMethod<JSAny?>('revokeObjectURL'.toJS, objectUrl);

    return PortableExportResult(
      filename: safeName,
      byteCount: bytes.length,
      sharedOrDownloaded: true,
    );
  }

  @override
  Future<String?> pickJsonFile() async {
    final completer = Completer<String?>();
    final document = globalContext.getProperty<JSObject>('document'.toJS);
    final input = document.callMethod<JSObject>(
      'createElement'.toJS,
      'input'.toJS,
    );
    input.setProperty('type'.toJS, 'file'.toJS);
    input.setProperty('accept'.toJS, '.json,application/json'.toJS);

    void onChange(JSObject event) {
      final files = input.getProperty<JSObject?>('files'.toJS);
      if (files == null ||
          (files.getProperty<JSNumber>('length'.toJS)).toDartInt == 0) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final file = files.callMethod<JSObject>('item'.toJS, 0.toJS);
      final textPromise = file.callMethod<JSPromise<JSString>>('text'.toJS);
      textPromise.toDart.then(
        (value) {
          if (!completer.isCompleted) completer.complete(value.toDart);
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(null);
        },
      );
    }

    input.setProperty('onchange'.toJS, onChange.toJS);
    input.callMethod<JSAny?>('click'.toJS);
    return completer.future;
  }
}
