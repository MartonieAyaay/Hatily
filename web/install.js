// "Install Hatily" support. Chrome/Edge/Android fire beforeinstallprompt when
// the site can be installed; we hold on to it so the app can show its own
// button. iPhone Safari never fires it, so the app shows instructions instead.
let deferredPrompt = null;

window.addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault();
  deferredPrompt = e;
});
window.addEventListener('appinstalled', () => { deferredPrompt = null; });

window.hatilyInstallState = function () {
  const standalone = window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true;
  if (standalone) return 'installed';
  if (deferredPrompt) return 'prompt';
  const ua = navigator.userAgent;
  const ios = /iPhone|iPad|iPod/.test(ua) || (ua.includes('Macintosh') && navigator.maxTouchPoints > 1);
  return ios ? 'ios' : 'none';
};

window.hatilyInstall = async function () {
  if (!deferredPrompt) return false;
  deferredPrompt.prompt();
  const { outcome } = await deferredPrompt.userChoice;
  deferredPrompt = null;
  return outcome === 'accepted';
};

// Remember "Not now" in this browser (best effort; storage can be blocked).
window.hatilyInstallDismissed = function () {
  try { return localStorage.getItem('hatily.installDismissed') === '1'; } catch (_) { return false; }
};
window.hatilyDismissInstall = function () {
  try { localStorage.setItem('hatily.installDismissed', '1'); } catch (_) {}
};
