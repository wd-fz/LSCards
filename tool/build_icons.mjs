// Original LSCards launcher artwork. Run with Node, Inkscape and ImageMagick
// from the repository root. Android uses paths at every density, including
// the launch window. All other platforms render the same geometry at build time.
import { mkdirSync, writeFileSync, readdirSync, mkdtempSync, rmSync, copyFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { execFileSync } from 'node:child_process';

const path = (fill, d) => ({fill, d});
const group = (angle, items) => ({angle, items});
const rect = (x, y, w, h, r) =>
  `M${x+r} ${y} h${w-2*r} q${r} 0 ${r} ${r} v${h-2*r} q0 ${r} ${-r} ${r} h${2*r-w} q${-r} 0 ${-r} ${-r} v${2*r-h} q0 ${-r} ${r} ${-r}Z`;
const gradients = {
  sea: [10, 5, 90, 94, '#195365', '#071824'],
  brass: [45, 31, 65, 79, '#FFF1AB', '#DE8737'],
  red: [38, 34, 46, 74, '#FF8046', '#BF3630'],
  sky: [52, 35, 58, 74, '#21697A', '#0A253A'],
  sun: [56, 38, 56, 65, '#FFAA41', '#FA4231'],
  enamel: [48, 45, 56, 57, '#FFFFEB', '#F7DC9F'],
};

const ink = '#081F32';
const background = [
  path('sea', 'M0 0H108V108H0Z'),
  path('#134256','M0 69L75 0H82L0 79Z'),
  path('#102F40','M25 108L108 37V54Z'),
];
const rear = rect(32, 30, 28, 46, 4);
const front = rect(38, 30, 35, 47, 4);
const cutout = rect(41, 33, 29, 41, 1.8);
const silhouette = 'M54 23 Q57 24 57.7 29 L58.3 40 L78.5 46 Q80 46.5 80 49 L80 53 L58 52 L56 68 L62 71 Q63 71.5 63 73 L63 75.5 L55 75 L54 78 L53 75 L45 75.5 L45 73 Q45 71.5 46 71 L52 68 L50 52 L28 53 L28 49 Q28 46.5 29.5 46 L49.7 40 L50.3 29 Q51 24 54 23Z';
const foreground = [
  group(-20, [
    path(ink, rect(30.5, 28.5, 31, 49, 5.5)),
    path('brass', rear),
    path('red', rect(34, 32, 24, 42, 2)),
    path('#FFF0B8', 'M34 58L63 35V39L34 63Z M34 66L63 43V45L34 68Z'),
  ]),
  group(10, [
    path(ink, rect(36.4, 28.4, 38.2, 50.2, 5.5)),
    path('brass', front),
    path('sky', cutout),
    path('sun', 'M68.5 51 A13 13 0 1 1 42.5 51 A13 13 0 1 1 68.5 51Z'),
    path('#35909B', 'M41 62L48 55L54 62L62 54L70 59V67H41Z'),
    path('#0A2A3B', 'M41 61L49 58L57 65L65 59L70 62V70H41Z'),
    path('#56B9B5', 'M41 68L65 67L41 70Z M55 71L70 69V71Z'),
  ]),
  group(45, [
    path('#FFA348', 'M49 53L52 53L47 71Z M56 53L59 53L61 71Z'),
    path(ink, 'M54 21.6 Q58.5 22.6 59.2 29L59.8 38.9L79 44.6Q81.5 45.5 81.5 49V54.6L59.4 53.5L57.6 67.2L63 70Q64.5 71 64.5 73V77L56 76.5L54 80.5L52 76.5L43.5 77V73Q43.5 71 45 70L50.4 67.2L48.6 53.5L26.5 54.6V49Q26.5 45.5 29 44.6L48.2 38.9L48.8 29Q49.5 22.6 54 21.6Z'),
    path('enamel', silhouette),
    path('#D49F59', 'M58.3 40L62 51L80 53L58 52L54 75L54 57Z M54 75L63 75.5V73Z'),
    path('#F25B34', 'M32 45.3L35 44.35V52.7L32 52.85Z M73 44.35L76 45.3V52.85L73 52.7Z M50.3 30Q54 27 57.7 30L57.9 33Q54 30 50.1 33Z'),
    path(ink, 'M54 37C58 37 56.5 46 54 50C51.5 46 50 37 54 37Z'),
    path('#65CFD4','M52.6 41Q52.7 37 55 38.7Z'),
  ]),
];
// Negative space separates the wings from the frame in themed launchers.
const mono = [
  group(-20, [path('#FFFFFF', 'M33 31H42L40 34H35V69L33 73Q32 72 32 70V33Z')]),
  group(10, [path('#FFFFFF','M41 30H57L60 33H41V62L38 66V33Q38 30 41 30Z M73 48V74Q73 77 70 77H44L47 74H70V47Z')]),
  group(45, [path('#FFFFFF', silhouette)]),
];

const write = (file, data) => {
  mkdirSync(dirname(file), {recursive:true});
  writeFileSync(file, data + '\n');
};
function draw(items, android, pad = '  ') {
  return items.map(({angle, items, fill, d}) => {
    if (items) {
      const open = android ? `group android:pivotX="54" android:pivotY="54" android:rotation="${angle}"` : `g transform="rotate(${angle} 54 54)"`;
      return `${pad}<${open}>\n${draw(items, android, pad+'  ')}\n${pad}</${android ? 'group' : 'g'}>`;
    }
    if (!android) return `${pad}<path fill="${gradients[fill] ? 'url(#'+fill+')' : fill}" d="${d}"/>`;
    if (!gradients[fill]) return `${pad}<path android:fillColor="${fill}" android:pathData="${d}"/>`;
    const [x,y,u,v,a,b] = gradients[fill];
    return `${pad}<path android:pathData="${d}">
${pad}  <aapt:attr name="android:fillColor">
${pad}    <gradient android:startX="${x}" android:startY="${y}" android:endX="${u}" android:endY="${v}"
${pad}        android:startColor="${a}" android:endColor="${b}" android:type="linear"/>
${pad}  </aapt:attr>
${pad}</path>`;
  }).join('\n');
}

function svg(scale, round = false) {
  const defs = Object.entries(gradients).map(([id,[x,y,u,v,a,b]]) =>
    `    <linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${x}" y1="${y}" x2="${u}" y2="${v}">
      <stop stop-color="${a}"/><stop offset="1" stop-color="${b}"/>
    </linearGradient>`).join('\n');
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 108 108">
  <defs>
${defs}
  </defs>
${round ? '  <rect width="108" height="108" rx="23" fill="url(#sea)"/>' : draw(background, false)}
  <g transform="translate(54 54) scale(${scale}) translate(-54 -54)">
${draw(foreground, false, '    ')}
  </g>
</svg>`;
}
write('web/icons/LSCards.svg', svg(1.56, true));

const res = 'android/app/src/main/res';
const xml = '<?xml version="1.0" encoding="utf-8"?>\n<!-- Generated by tool/build_icons.mjs -->';
const ns = 'xmlns:android="http://schemas.android.com/apk/res/android"';
function vector(file, items, size = 108) {
  write(`${res}/${file}.xml`, `${xml}
<vector ${ns}
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="${size}dp" android:height="${size}dp"
    android:viewportWidth="108" android:viewportHeight="108">
${items}
</vector>`);
}
vector('drawable/launcher_sky', draw(background, true));
vector('drawable/launcher_flight', draw(foreground, true));
vector('drawable/launcher_mono', draw(mono, true));
vector('mipmap-anydpi/ic_launcher', `${draw(background, true)}
  <group android:pivotX="54" android:pivotY="54" android:scaleX="1.5" android:scaleY="1.5">
${draw(foreground, true, '    ')}
  </group>`, 48);
for (const api of [26, 33]) {
  write(`${res}/mipmap-anydpi-v${api}/ic_launcher.xml`, `${xml}
<adaptive-icon ${ns}>
  <background android:drawable="@drawable/launcher_sky"/>
  <foreground android:drawable="@drawable/launcher_flight"/>${api === 33 ? '\n  <monochrome android:drawable="@drawable/launcher_mono"/>' : ''}
</adaptive-icon>`);
}

// Export native pixel sizes directly from the paths, without downsampling.
const dir = mkdtempSync(join(tmpdir(), 'lscards-'));
try {
  const raster = (size, shape = 'square') => {
    const name = join(dir, shape + size);
    const rounded = shape === 'round';
    write(name + '.svg', svg(shape === 'maskable' ? 1.28 : 1.56, rounded));
    execFileSync('inkscape', [name + '.svg', '-w', String(size), '-o', name + '.png',
      '--export-png-color-mode=' + (rounded ? 'RGBA_8' : 'RGB_8')], {stdio:'pipe'});
    return name + '.png';
  };
  for (const size of [192, 512]) {
    copyFileSync(raster(size), `web/icons/Icon-${size}.png`);
    copyFileSync(raster(size, 'maskable'), `web/icons/Icon-maskable-${size}.png`);
  }
  copyFileSync(raster(64, 'round'), 'web/favicon.png');
  const ico = [16, 24, 32, 48, 64, 128, 256].map(n => raster(n, 'round'));
  execFileSync('convert', [...ico, 'windows/runner/resources/app_icon.ico']);
  for (const platform of ['ios', 'macos']) {
    const out = platform + '/Runner/Assets.xcassets/AppIcon.appiconset';
    for (const file of readdirSync(out).filter(f => f.endsWith('.png'))) {
      const [, size, scale] = file.match(/(?:Icon-App-|app_icon_)([\d.]+)(?:x[\d.]+@(\d)x)?\.png$/);
      const icon = raster(Number(size) * Number(scale || 1), platform === 'ios' ? 'square' : 'round');
      copyFileSync(icon, join(out, file));
    }
  }
} finally {
  rmSync(dir, {recursive:true, force:true});
}
