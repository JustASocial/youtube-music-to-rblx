import fs from "node:fs";
import path from "node:path";
import { Resvg } from "@resvg/resvg-js";

const OUT_DIR = path.join(process.cwd(), "assets", "icons");
fs.mkdirSync(OUT_DIR, { recursive: true });

// Google Material Symbols Rounded (official gstatic CDN)
const MATERIAL_ICONS = [
  { name: "home", symbol: "home", fill: true },
  { name: "explore", symbol: "explore", fill: false },
  { name: "library_music", symbol: "library_music", fill: false },
  { name: "menu", symbol: "menu", fill: false },
  { name: "search", symbol: "search", fill: false },
  { name: "close", symbol: "close", fill: false },
  { name: "play_arrow", symbol: "play_arrow", fill: true },
  { name: "pause", symbol: "pause", fill: true },
  { name: "skip_previous", symbol: "skip_previous", fill: true },
  { name: "skip_next", symbol: "skip_next", fill: true },
  { name: "thumb_up", symbol: "thumb_up", fill: false },
  { name: "thumb_up_filled", symbol: "thumb_up", fill: true },
  { name: "thumb_down", symbol: "thumb_down", fill: false },
  { name: "more_vert", symbol: "more_vert", fill: false },
  { name: "volume_up", symbol: "volume_up", fill: true },
  { name: "volume_off", symbol: "volume_off", fill: true },
  { name: "repeat", symbol: "repeat", fill: false },
  { name: "repeat_one", symbol: "repeat_one", fill: false },
  { name: "shuffle", symbol: "shuffle", fill: false },
  { name: "download", symbol: "download", fill: false },
  { name: "download_done", symbol: "download_done", fill: false },
  { name: "keyboard_arrow_down", symbol: "keyboard_arrow_down", fill: false },
  { name: "keyboard_arrow_up", symbol: "keyboard_arrow_up", fill: false },
  { name: "music_note", symbol: "music_note", fill: true },
  { name: "smart_display", symbol: "smart_display", fill: false },
  { name: "add", symbol: "add", fill: false },
  { name: "push_pin", symbol: "push_pin", fill: true },
  { name: "chevron_left", symbol: "chevron_left", fill: false },
  { name: "chevron_right", symbol: "chevron_right", fill: false },
  { name: "remove", symbol: "remove", fill: false },
  { name: "settings", symbol: "settings", fill: false },
  { name: "queue_music", symbol: "queue_music", fill: false },
  { name: "playlist_add", symbol: "playlist_add", fill: false },
  { name: "playlist_play", symbol: "playlist_play", fill: false },
  { name: "edit", symbol: "edit", fill: false },
  { name: "delete", symbol: "delete", fill: false },
  { name: "history", symbol: "history", fill: false },
  { name: "content_copy", symbol: "content_copy", fill: false },
  { name: "lyrics", symbol: "lyrics", fill: false },
];

function addTextChunk(png, key, val) {
  const crcTable = addTextChunk.crcTable || (addTextChunk.crcTable = (() => {
    const t = new Uint32Array(256);
    for (let i = 0; i < 256; i++) {
      let c = i;
      for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      t[i] = c >>> 0;
    }
    return t;
  })());
  const crc32 = (buf) => {
    let c = 0xffffffff;
    for (let i = 0; i < buf.length; i++) c = crcTable[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
    return (c ^ 0xffffffff) >>> 0;
  };
  const data = Buffer.from(`${key}\0${val}`);
  const type = Buffer.from("tEXt");
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([type, data])), 0);
  const iend = png.subarray(png.length - 12);
  return Buffer.concat([png.subarray(0, png.length - 12), len, type, data, crcBuf, iend]);
}

function renderSvgToPng(svgStr, width, outPath) {
  const resvg = new Resvg(svgStr, {
    fitTo: { mode: "width", value: width },
    background: "rgba(0,0,0,0)",
  });
  const pngData = addTextChunk(resvg.render().asPng(), "ytm-icon", "v4");
  fs.writeFileSync(outPath, pngData);
}

for (const ic of MATERIAL_ICONS) {
  const variant = ic.fill ? "fill1" : "default";
  const url = `https://fonts.gstatic.com/s/i/short-term/release/materialsymbolsrounded/${ic.symbol}/${variant}/48px.svg`;
  const res = await fetch(url);
  if (!res.ok) {
    throw new Error(`Failed to fetch ${ic.symbol}: ${res.status}`);
  }
  let svg = await res.text();
  // Force crisp white fill
  svg = svg.replace("<svg ", '<svg fill="#ffffff" ');
  svg = svg.replace(/<path /g, '<path fill="#ffffff" ');
  renderSvgToPng(svg, 128, path.join(OUT_DIR, `${ic.name}.png`));
  console.log(`Generated ${ic.name}.png`);
}

// Official YouTube Music Logo (128x128)
const ytmLogoSvg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 176 176" width="128" height="128">
  <circle cx="88" cy="88" r="88" fill="#FF0000"/>
  <circle cx="88" cy="88" r="54" fill="none" stroke="#FFFFFF" stroke-width="9"/>
  <polygon points="73,63 73,113 116,88" fill="#FFFFFF"/>
</svg>`;
renderSvgToPng(ytmLogoSvg, 128, path.join(OUT_DIR, "ytm_logo.png"));
console.log("Generated ytm_logo.png");

// Smooth MacBook-style Top Notch / Dynamic Island (512x112)
const notchSvg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 112" width="512" height="112">
  <path d="M 0,0 C 32,0 38,96 76,96 L 436,96 C 474,96 480,0 512,0 Z" fill="#101010"/>
  <path d="M 0,1 C 32,1 38,96 76,96 L 436,96 C 474,96 480,1 512,1" fill="none" stroke="rgba(255,255,255,0.22)" stroke-width="2.5"/>
</svg>`;
renderSvgToPng(notchSvg, 512, path.join(OUT_DIR, "notch.png"));
console.log("Generated notch.png");

// Concave liquid-plasticine shoulder fillets (white for ImageColor3 tinting)
const shoulderLeftSvg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" width="32" height="32">
  <path d="M 0,0 L 32,0 L 32,32 C 32,12 18,0 0,0 Z" fill="#FFFFFF"/>
</svg>`;
renderSvgToPng(shoulderLeftSvg, 32, path.join(OUT_DIR, "notch_shoulder_left.png"));

const shoulderRightSvg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" width="32" height="32">
  <path d="M 32,0 L 0,0 L 0,32 C 0,12 14,0 32,0 Z" fill="#FFFFFF"/>
</svg>`;
renderSvgToPng(shoulderRightSvg, 32, path.join(OUT_DIR, "notch_shoulder_right.png"));
console.log("Generated notch shoulder fillets");
