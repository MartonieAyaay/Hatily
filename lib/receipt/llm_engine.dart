// llama.cpp needs dart:ffi, which browsers don't have. Web builds get a stub
// that reports the local model as unavailable, so scanning uses Stage 1 only.
export 'llm_engine_stub.dart' if (dart.library.ffi) 'llm_engine_native.dart';
