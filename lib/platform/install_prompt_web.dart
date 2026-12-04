import 'dart:js_interop';

import 'install_prompt.dart';

// Defined in web/install.js.
@JS('hatilyInstallState')
external JSString _state();
@JS('hatilyInstall')
external JSPromise<JSBoolean> _install();
@JS('hatilyInstallDismissed')
external JSBoolean _dismissed();
@JS('hatilyDismissInstall')
external void _dismiss();

InstallState installState() {
  try {
    return switch (_state().toDart) {
      'installed' => InstallState.installed,
      'prompt' => InstallState.prompt,
      'ios' => InstallState.ios,
      _ => InstallState.none,
    };
  } catch (_) {
    return InstallState.none;
  }
}

Future<bool> install() async {
  try {
    return (await _install().toDart).toDart;
  } catch (_) {
    return false;
  }
}

bool installDismissed() {
  try {
    return _dismissed().toDart;
  } catch (_) {
    return false;
  }
}

void dismissInstall() {
  try {
    _dismiss();
  } catch (_) {}
}
