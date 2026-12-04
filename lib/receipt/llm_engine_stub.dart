import 'receipt_models.dart';

/// Web stand-in for the llama.cpp engine. Same API, never available.
class LocalLlm {
  LocalLlm._();
  static final instance = LocalLlm._();

  static String? libraryPath;

  bool get isLoaded => false;

  Future<bool> isAvailable() async => false;

  Future<({List<ParsedItem> items, double total})> parseLines(List<String> lines) =>
      Future.error(UnsupportedError('The local model is not available in the browser'));

  Future<void> unload() async {}
}
