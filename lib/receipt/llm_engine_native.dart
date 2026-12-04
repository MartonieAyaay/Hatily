import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:llama_cpp_dart/llama_cpp_dart.dart';

import 'model_downloader.dart';
import 'receipt_models.dart';

/// Stage 2: on-device LLM via llama.cpp, used only when the regex pass fails.
///
/// The model is loaded lazily in a background isolate (LlamaParent) and is
/// unloaded after [idleTimeout] without use, so phones with 4 GB of RAM don't
/// keep ~1 GB resident while the app sits in the background.
class LocalLlm {
  LocalLlm._();
  static final instance = LocalLlm._();

  static const idleTimeout = Duration(seconds: 30);

  static const _systemPrompt =
      'Parse these receipt lines into JSON. Separate each purchased item name from its price, '
      'merge multi-line wrapped items, expand obvious retail abbreviations if clear, and exclude '
      'subtotals, tax, discounts, and change. Output strictly valid JSON matching: '
      '{"items": [{"item": string, "price": number}], "total": number}.';

  /// GBNF grammar that forces output to the exact JSON shape above.
  static const _grammar = r'''
root   ::= "{" ws "\"items\"" ws ":" ws "[" ws (item (ws "," ws item)*)? ws "]" ws "," ws "\"total\"" ws ":" ws number ws "}"
item   ::= "{" ws "\"item\"" ws ":" ws string ws "," ws "\"price\"" ws ":" ws number ws "}"
string ::= "\"" ([^"\\\n] | "\\" ["\\/bfnrt])* "\""
number ::= "-"? [0-9]+ ("." [0-9]+)?
ws     ::= [ \t\n]*
''';

  LlamaParent? _llama;
  Future<void>? _loading;
  Timer? _idleTimer;
  Future<void> _queue = Future.value();

  /// Optional override for where libllama lives (e.g. bundled next to the exe).
  static String? libraryPath;

  bool get isLoaded => _llama != null;

  Future<bool> isAvailable() => ModelDownloader.isDownloaded();

  Future<void> _ensureLoaded() async {
    if (_llama != null) return;
    _loading ??= () async {
      if (libraryPath != null) Llama.libraryPath = libraryPath;
      final file = await ModelDownloader.modelFile();
      final sampler = SamplerParams()
        ..temp = 0
        ..topK = 1
        ..grammarStr = _grammar
        ..grammarRoot = 'root';
      final ctx = ContextParams()
        ..nCtx = 2048
        ..nPredict = 1024
        ..nThreads = _threads
        ..nThreadsBatch = _threads;
      // nGpuLayers=99 offloads to Metal/Vulkan/CUDA where libllama was built
      // with it; llama.cpp falls back to CPU automatically when it wasn't.
      final model = ModelParams()..nGpuLayers = 99;
      final parent = LlamaParent(
        LlamaLoad(path: file.path, modelParams: model, contextParams: ctx, samplingParams: sampler),
      );
      await parent.init();
      _llama = parent;
    }();
    try {
      await _loading;
    } finally {
      _loading = null;
    }
  }

  static int get _threads {
    final n = Platform.numberOfProcessors;
    return n <= 2 ? 1 : (n > 8 ? 6 : n - 1);
  }

  /// Parses reconstructed text rows. Never sees the image.
  Future<({List<ParsedItem> items, double total})> parseLines(List<String> lines) {
    // Serialize calls: one generation at a time on one context.
    final result = _queue.then((_) => _run(lines));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<({List<ParsedItem> items, double total})> _run(List<String> lines) async {
    _idleTimer?.cancel();
    try {
      await _ensureLoaded();
      final llama = _llama!;
      final prompt =
          '<|im_start|>system\n$_systemPrompt<|im_end|>\n'
          '<|im_start|>user\n${lines.join('\n')}<|im_end|>\n'
          '<|im_start|>assistant\n';

      final buf = StringBuffer();
      final sub = llama.stream.listen(buf.write);
      try {
        final id = await llama.sendPrompt(prompt);
        await llama.waitForCompletion(id).timeout(const Duration(seconds: 90));
      } finally {
        await sub.cancel();
      }
      return _decode(buf.toString());
    } finally {
      _idleTimer = Timer(idleTimeout, unload);
    }
  }

  static ({List<ParsedItem> items, double total}) _decode(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) throw const FormatException('Model returned no JSON');
    final json = jsonDecode(raw.substring(start, end + 1)) as Map<String, dynamic>;
    final items = (json['items'] as List)
        .map((e) => ParsedItem((e['item'] as String).trim(), (e['price'] as num).toDouble()))
        .where((i) => i.item.isNotEmpty)
        .toList();
    return (items: items, total: (json['total'] as num).toDouble());
  }

  /// Releases the model and context memory. Safe to call any time.
  Future<void> unload() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    final llama = _llama;
    _llama = null;
    await llama?.dispose();
  }
}
