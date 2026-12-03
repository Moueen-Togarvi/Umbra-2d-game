#!/usr/bin/env bash
# Builds Umbra for the web and packs it into a zip:
#   bash tool/playables/package.sh            -> dist/umbra-playables.zip (YouTube)
#   bash tool/playables/package.sh web        -> dist/umbra-web.zip (itch.io:
#                                                no YouTube script)
#   bash tool/playables/package.sh crazygames -> dist/umbra-crazygames.zip
#                                                (CrazyGames SDK v3 script,
#                                                CrazyGames size limits)
# Checks the rules that can be checked locally: file names, file and bundle
# sizes, file count, and no leftover development pages.
#   bash tool/playables/package.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
export PATH="$HOME/.local/flutter-sdk/bin:$HOME/.local/bin:$PATH"

# CanvasKit is shipped inside the bundle, not fetched from a CDN: Playables
# allows calls only to Google and YouTube APIs.
flutter --no-version-check build web --release --no-web-resources-cdn --base-href /

TARGET="${1:-playables}"
DIST="dist/$TARGET"
rm -rf "$DIST" && mkdir -p "$DIST"
cp -r build/web/. "$DIST/"
# Development pages are not part of the game.
rm -f "$DIST/footsteps.html" "$DIST/sounds.html"
# Relative paths: the game is served from wherever YouTube puts it.
sed -i 's#<base href="/">#<base href="./">#' "$DIST/index.html"
if [ "$TARGET" = web ] || [ "$TARGET" = crazygames ]; then
  # Other sites: drop the YouTube Playables SDK and its comment.
  python3 - "$DIST/index.html" <<'STRIP'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r'\s*<!-- YouTube Playables SDK.*?-->', '', s, flags=re.S)
s = re.sub(r'\s*<script src="https://www.youtube.com/game_api/v1"></script>', '', s)
open(p, 'w').write(s)
STRIP
fi
if [ "$TARGET" = crazygames ]; then
  # The CrazyGames SDK loads in the head, before the game code. Long presses
  # and double taps must not select the page or open the magnifier on
  # tablets (CrazyGames technical requirements).
  python3 - "$DIST/index.html" <<'CG'
import sys
p = sys.argv[1]
s = open(p).read()
sdk = ('  <!-- CrazyGames SDK v3: must load before any game code. -->\n'
       '  <script src="https://sdk.crazygames.com/crazygames-sdk-v3.js"></script>\n'
       '  <!-- Render at most 1.25 device pixels per CSS pixel: on a 2x screen\n'
       '       the canvas has 2.5x fewer pixels to fill each frame, and the\n'
       '       fogged art looks the same. Read by Flutter at start-up. -->\n'
       '  <script>(function(){var r=Math.min(window.devicePixelRatio||1,1.25);'
       'try{Object.defineProperty(window,"devicePixelRatio",'
       '{get:function(){return r;},configurable:true});}catch(e){}})();</script>\n')
assert '</head>' in s and 'crazygames-sdk' not in s
s = s.replace('</head>', sdk + '</head>', 1)
old = '<style>html, body { background-color: #0B0B0B; }</style>'
assert old in s
s = s.replace(old, '<style>html, body { background-color: #0B0B0B; '
              '-webkit-user-select: none; -moz-user-select: none; '
              '-ms-user-select: none; user-select: none; '
              '-webkit-touch-callout: none; }</style>', 1)
open(p, 'w').write(s)
CG
  # The build is dart2js with the CanvasKit renderer, which loads only
  # canvaskit/canvaskit.{js,wasm} or canvaskit/chromium/canvaskit.{js,wasm}.
  # The Skwasm, WIMP and WebParagraph renderers and the debug symbol files
  # are never fetched; CrazyGames counts every file, so they are left out.
  rm -rf "$DIST/canvaskit/webparagraph"
  rm -f "$DIST"/canvaskit/skwasm* "$DIST"/canvaskit/wimp*
  find "$DIST" -name '*.symbols' -delete
  test -f "$DIST/canvaskit/canvaskit.wasm"
  test -f "$DIST/canvaskit/chromium/canvaskit.wasm"
fi

python3 - "$DIST" "$TARGET" <<'PY'
import os, re, sys, zipfile

root = sys.argv[1]
MiB = 1024 * 1024
name_ok = re.compile(r'^[A-Za-z0-9_.\-]+$')
problems = []
files = []
for dirpath, _, names in os.walk(root):
    for n in names:
        full = os.path.join(dirpath, n)
        rel = os.path.relpath(full, root)
        files.append((rel, os.path.getsize(full)))
        for part in rel.split(os.sep):
            if not name_ok.match(part):
                problems.append(f'file name not allowed: {rel}')
                break

total = sum(size for _, size in files)
largest = max(files, key=lambda f: f[1])
if len(files) > 8000:
    problems.append(f'{len(files)} files (limit 8000)')
if total > 250 * MiB:
    problems.append(f'total {total / MiB:.1f} MiB (limit 250 MiB)')
for rel, size in files:
    if size > 30 * MiB:
        problems.append(f'{rel} is {size / MiB:.1f} MiB (limit 30 MiB)')

# The initial bundle: what the page needs before the menu is ready (the
# loader, the engine, the game code and the title screen's picture).
initial_names = {
    'index.html', 'flutter.js', 'flutter_bootstrap.js', 'main.dart.js',
    'manifest.json', 'version.json',
    os.path.join('canvaskit', 'canvaskit.js'),
    os.path.join('canvaskit', 'canvaskit.wasm'),
    os.path.join('assets', 'assets', 'images', 'ui', 'menu_background_chase.png'),
    os.path.join('assets', 'assets', 'images', 'grain.png'),
}
initial = sum(size for rel, size in files if rel in initial_names)
if initial > 30 * MiB:
    problems.append(f'initial bundle {initial / MiB:.1f} MiB (limit 30 MiB)')

if sys.argv[2] == 'crazygames':
    # https://docs.crazygames.com/requirements/technical/ : at most 1500
    # files and 250 MB with the SDK; the initial download (until the first
    # gameplayStart) at most 50 MB, and 20 MB for the mobile homepage. The
    # initial download is measured in a browser, not here.
    if len(files) > 1500:
        problems.append(f'{len(files)} files (CrazyGames limit 1500)')
    for rel, _ in files:
        if rel.endswith('.symbols') or rel.startswith(os.path.join('canvaskit', 'skwasm')):
            problems.append(f'unused renderer file left in: {rel}')
    index = open(os.path.join(root, 'index.html')).read()
    if 'crazygames-sdk-v3.js' not in index:
        problems.append('index.html does not load the CrazyGames SDK')
    if 'youtube.com/game_api' in index:
        problems.append('index.html still loads the YouTube Playables SDK')

print(f'files: {len(files)}   total: {total / MiB:.1f} MiB   '
      f'initial: {initial / MiB:.1f} MiB   largest: {largest[0]} '
      f'({largest[1] / MiB:.1f} MiB)')
if problems:
    print('PROBLEMS:')
    for p in problems:
        print('  - ' + p)
    sys.exit(1)

out = os.path.join('dist', f'umbra-{sys.argv[2]}.zip')
if os.path.exists(out):
    os.remove(out)
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zf:
    for rel, _ in files:
        zf.write(os.path.join(root, rel), rel)
print(f'wrote {out} ({os.path.getsize(out) / MiB:.1f} MiB)')
PY
