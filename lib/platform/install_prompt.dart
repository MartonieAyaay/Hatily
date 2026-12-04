// Installing Hatily as an app from the browser (PWA). Only meaningful on web;
// native builds get a stub that reports there is nothing to install.
export 'install_prompt_stub.dart' if (dart.library.js_interop) 'install_prompt_web.dart';

enum InstallState {
  /// Already running as an installed app.
  installed,

  /// The browser can show its install dialog (Chrome, Edge, Android).
  prompt,

  /// iPhone/iPad: install by hand with Share > Add to Home Screen.
  ios,

  /// Not installable here, or not a browser.
  none,
}
