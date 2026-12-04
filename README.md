# Hatily

Split the bill with your group. One person makes a reusable **Hatily group**, anyone sets up a **session** (a dinner night, a trip) by scanning the receipt or typing items, everyone taps the items they had, and a map shows who owes whom.

- **Home:** a dashboard with what friends owe you and what you owe across all groups, shortcuts, and your groups with your balance in each.
- **Groups:** reusable, joined with a 6-letter invite code.
- **Sessions:** scan a receipt or add items by hand. The receipt text is kept so anyone can read it. Only the person who set up the session can change its items or close it.
  - **Overview** at the top: what's still owed as "paid/left to pay" per person, plus who has paid and who hasn't.
  - **Per item:** who had it (stacked avatars), your share, an **Unpaid ▾ / Paid** button to pay for just that item, the way you paid (e.g. GCash) and a link to your proof, and receipt photos attached to the item.
  - **Ways to pay:** the session maker ticks the accepted methods (Cash, GCash, Maya, …); people pick one when they pay.
  - **Choose who's in the ambagan:** the session maker (or head) ticks who chips in for every item on one screen.
- **Profiles:** everyone picks their own name, plus an emoji avatar and color or a photo. Nobody needs an email or password; accounts are anonymous.
- **Head user controls** (Group settings):
  - *Who can change what people owe:* **Everyone** (each person ticks their own items and records their own payments) or **Only me** (only the head, and whoever set up the session).
  - *When someone pays, is it done?* **I check it first** (payments wait until the head confirms; only the head can) or **Paid means done** (payments count straight away).
  - *Ask for proof of payment:* when this is on, a payment can't be saved without a photo or screenshot.
  - All three are enforced by the database, not just the app.
- **Who owes who map:** avatars sit on a circle, with arrows pointing to the person who should be paid, labelled with the amount. Debts between the same two people cancel out. The same information is listed in words underneath.
- **UI:** light, finance-app style green theme (white cards on grey, gradient balance cards, pill buttons), large text, 48 px+ tap targets and screen-reader labels.

## Receipt scanning: offline, free, every device

`parseReceipt(imageFile)` lives in [lib/receipt/receipt_parser.dart](lib/receipt/receipt_parser.dart) and returns `{items, total, source: regex | local_llm}`.

| Stage | What | Where |
|---|---|---|
| 1a OCR | ML Kit on Android and iOS. Tesseract (`tesseract … tsv`) on Windows, macOS and Linux. Tesseract.js on web. | [ocr_engine.dart](lib/receipt/ocr_engine.dart) |
| 1b Rows | Sort by y-center, group rows within `0.5 × median height`, sort each row by x, rebuild lines | [row_grouper.dart](lib/receipt/row_grouper.dart) |
| 1c Regex | Split the price off the end of each line, classify the line (item / total / tax / discount / ignore), check that the items add up to the total | [regex_parser.dart](lib/receipt/regex_parser.dart) |
| 2 Local LLM | llama.cpp running Qwen2.5-1.5B-Instruct Q4_K_M (~940 MB), `temperature 0`, GBNF grammar forcing the JSON shape. It only sees the text lines. | [llm_engine.dart](lib/receipt/llm_engine.dart) |

The LLM runs **only** when the math check fails, when no items were found, or when the person taps **Clean item names**. The model is never bundled with the app. It's offered on the home screen (with a "Not now" option) and downloaded with a resumable progress bar ([model_downloader.dart](lib/receipt/model_downloader.dart)). If it isn't downloaded, fails to load or returns bad output, the regex result is used. The model is unloaded after 30 s idle and immediately when the app goes to the background.

## Setup

### 1. Flutter

Install Flutter 3.35+ and generate the platform folders. This doesn't touch `lib/`.

```sh
flutter create --org com.hatily --platforms=android,ios,windows,macos,linux,web .
flutter pub get
flutter test
```

### 2. Supabase (free tier)

1. Create a project at supabase.com.
2. Go to **Authentication → Sign In / Providers** and turn on **Anonymous sign-ins**.
3. In **SQL Editor**, run each file in [supabase/migrations/](supabase/migrations/) in order:

   | File | Adds |
   |---|---|
   | `0001_init.sql` | tables, row-level security, realtime, storage buckets |
   | `0002_grants.sql` | API grants for signed-in users |
   | `0003_payment_methods_and_item_receipts.sql` | ways to pay, receipt photos on items |
   | `0004_item_payments.sql` | paying for a single item |
   | `0005_payment_approval.sql` | the head's "payments need approval" setting |

   Each file only needs to run once. New files are added for later changes, so run any you haven't run yet.
4. Copy `config/supabase.example.json` to `config/supabase.json` (git-ignored), fill in your project URL and publishable key, and pass it with `--dart-define-from-file=config/supabase.json`. Or pass the values directly:

```sh
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_...
```

`SUPABASE_KEY` is the project's publishable key (or the legacy anon key). These keys are meant to be public; row-level security protects the data.

### Run it in a browser (localhost)

```sh
flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...
```

Press F12 and then Ctrl+Shift+M in Chrome to view it at phone size. To open it on a real phone on the same Wi-Fi:

```sh
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080 --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...
```

Then open `http://<your PC's IP>:8080` on the phone.

`flutter run` uses a lot of memory. A lighter option is to build once and serve the files:

```sh
flutter build web --release --dart-define-from-file=config/supabase.json
python scripts/serve.py        # http://localhost:8080, also reachable from your phone
```

`serve.py` tells browsers not to cache, so after each rebuild a normal refresh shows the new version.

### Demo data

[scripts/mock_users.py](scripts/mock_users.py) fills Supabase with pretend people so you can see the app with real-looking data. It reads `config/supabase.json` and keeps the mock accounts in `config/mock_users.json` (git-ignored).

```sh
python scripts/mock_users.py                  # demo group "Barkada Dinners", prints its invite code
python scripts/mock_users.py extras           # ways to pay and an item receipt
python scripts/mock_users.py add-me           # after you join: puts you on some items, so you owe people
python scripts/mock_users.py fill-group CODE  # fill a group YOU made (you're head) with friends and sessions
python scripts/mock_users.py cleanup          # delete the demo group
```

On web, receipts are read with Tesseract.js in the browser ([web/ocr.js](web/ocr.js)). The first scan downloads about 15 MB of OCR data, which the browser then caches. The local LLM step and the model download are hidden on web.

### 3. Platform permissions

- **iOS** (`ios/Runner/Info.plist`): add `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`. Set the minimum iOS version to 15.5 or higher, which ML Kit requires (`platform :ios, '15.5'` in the Podfile).
- **Android**: `minSdkVersion 21` or higher. image_picker needs no extra permissions.
- **macOS** (`macos/Runner/*.entitlements`): add `com.apple.security.network.client` and `com.apple.security.files.user-selected.read-only`.

### 4. Desktop OCR: Tesseract

This is a one-time install. It's free and works offline.

- Windows: `winget install UB-Mannheim.TesseractOCR` (the app looks in `C:\Program Files\Tesseract-OCR` automatically)
- macOS: `brew install tesseract`
- Linux: `sudo apt install tesseract-ocr`

If Tesseract isn't installed, the app says so and people can still add items by hand.

### 5. llama.cpp native library (optional Stage 2)

`llama_cpp_dart` doesn't ship prebuilt binaries. Build `libllama` for each platform you ship ([llama.cpp build docs](https://github.com/ggml-org/llama.cpp/blob/master/docs/build.md)), turning on the GPU backend where one is available:

| Platform | Library | GPU flag |
|---|---|---|
| Android | `libllama.so` in `android/app/src/main/jniLibs/<abi>/` | `-DGGML_VULKAN=ON` (CPU fallback is automatic) |
| iOS / macOS | `libllama.dylib` / framework bundled in Runner | Metal is on by default |
| Windows | `llama.dll` next to the exe | `-DGGML_VULKAN=ON` or `-DGGML_CUDA=ON` |
| Linux | `libllama.so` next to the binary | `-DGGML_VULKAN=ON` |

If the library sits somewhere non-standard, set `LocalLlm.libraryPath` in `main()`. If the library is missing, Stage 2 quietly turns off and scanning keeps working on Stage 1.

## Deploy (Vercel, from GitHub)

[vercel.json](vercel.json) tells Vercel to run [scripts/vercel-build.sh](scripts/vercel-build.sh), which downloads Flutter (pinned to 3.50.1) on Vercel's build machine and builds into `build/web`.

1. In Vercel, click **Add New → Project** and import the GitHub repo. Leave the framework preset as **Other**; `vercel.json` supplies the build settings.
2. Under **Environment Variables**, add `SUPABASE_URL` and `SUPABASE_KEY` (the publishable key).
3. Deploy. Every push to the production branch redeploys. Builds take a few minutes because Flutter is downloaded each time.

The deployed site is installable as an app (PWA): **Install** in Chrome, Edge or Android, or **Share → Add to Home Screen** on iPhone.

## Project layout

```
lib/
  main.dart                  startup, anonymous sign-in, app lifecycle (frees LLM RAM)
  data/repo.dart             every Supabase read/write, live streams, group debt math
  logic/split_calculator.dart  integer-cent splitting and pairwise netting (pure Dart)
  models/models.dart
  receipt/                   offline OCR → rows → regex → local LLM pipeline
  ui/theme.dart              green finance-style theme and extra colors (HatilyColors)
  ui/session_overview.dart   paid/left, paid and not-paid panels at the top of a session
  ui/debt_map.dart           the who-owes-who map
  ui/payment_methods.dart    ways-to-pay checkboxes
  ui/screens/                home, group, session, ambagan, scan review, settings, profile, model download
supabase/migrations/         schema + row-level security, run in order
scripts/                     Vercel build, local server, demo data
test/                        parser, row grouping, split math and theme tests
```

## How splitting works

Each item is split equally between the people ticked on it. Amounts are worked out in whole cents, and leftover cents go to sharers in a fixed order, so the shares always add up exactly to the bill. Confirmed payments to the payer reduce what each person owes. If the group needs approval, a payment stays "waiting" until the head confirms it; otherwise it counts straight away. Items nobody has ticked are flagged rather than silently split.
