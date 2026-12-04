import 'install_prompt.dart';

InstallState installState() => InstallState.none;
Future<bool> install() async => false;
bool installDismissed() => true;
void dismissInstall() {}
