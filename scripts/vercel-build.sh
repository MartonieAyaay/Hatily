#!/usr/bin/env bash
# Builds the Flutter web app on Vercel, whose build machines don't include
# Flutter. Downloads a pinned Flutter SDK, then builds into build/web.
#
# Set these in Vercel > Project > Settings > Environment Variables:
#   SUPABASE_URL  e.g. https://xxxx.supabase.co
#   SUPABASE_KEY  the project's publishable key (sb_publishable_...)
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.1}"
FLUTTER_DIR="${FLUTTER_DIR:-$HOME/flutter}"

if [ -z "${SUPABASE_URL:-}" ] || [ -z "${SUPABASE_KEY:-}" ]; then
  echo "Missing SUPABASE_URL or SUPABASE_KEY. Add them in Vercel > Settings > Environment Variables." >&2
  exit 1
fi

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  echo "Downloading Flutter $FLUTTER_VERSION..."
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi
export PATH="$FLUTTER_DIR/bin:$PATH"

flutter config --no-analytics >/dev/null
flutter --version
flutter pub get
flutter build web --release --no-wasm-dry-run \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_KEY="$SUPABASE_KEY"
