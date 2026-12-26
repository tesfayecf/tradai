#!/usr/bin/env node
// Draws the brand proposals and the Google Play images: icons, banners and phone screenshots.
//
//   node tool/store/render.mjs <shots-dir>
//
// Also writes store/brand/index.html, the page that compares the proposals.
// <shots-dir> holds the screens that test/screens_preview_test.dart renders (see store/README.md for
// the command). Output goes to store/. Needs Google Chrome (CHROME overrides the command) and
// internet for the typefaces (Google Fonts, all under the SIL Open Font License).

import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const OUT = join(ROOT, "store");
const CHROME = process.env.CHROME ?? "google-chrome";
const shots = process.argv[2];
if (!shots || !existsSync(shots)) {
  console.error("usage: node tool/store/render.mjs <shots-dir>");
  process.exit(1);
}

// --- Marks, on a 512 x 512 grid. Every one is the same after half a turn. ---

const turned = (svg) => `<g transform="rotate(180 256 256)">${svg}</g>`;
const path = (d, fill) => `<path fill="${fill}" d="${d}"/>`;

// The app's own bubble: round, with one tight corner towards the person it belongs to.
const bubble = (fill) => path("M205 267 H339 A69 69 0 0 1 408 336 A69 69 0 0 1 339 405 H150 A14 14 0 0 1 136 391 V336 A69 69 0 0 1 205 267 Z", fill);

const wedge = (x) => {
  const p = (a, b) => `${(x + a * 1.16).toFixed(1)} ${(104 + b * 1.16).toFixed(1)}`;
  return `M${p(44, 0)} L${p(82, 0)} Q${p(90, 0)} ${p(88.5, 8)} L${p(73, 114)} Q${p(71, 126)} ${p(59, 126)} L${p(9, 126)} Q${p(-5, 126)} ${p(0, 112)} L${p(34, 8)} Q${p(37, 0)} ${p(44, 0)} Z`;
};
const quote = (fill) => path(`${wedge(98)} ${wedge(210)}`, fill);
const half = (fill) => path("M150 270 H414 A132 132 0 0 1 150 270 Z", fill);
const hook = (color) => `<path fill="none" stroke="${color}" stroke-width="74" d="M256 256 V322 Q256 386 318 386 H352"/>`;

export const directions = [
  {
    id: "1-face-to-face",
    name: "Face to face",
    idea: "The app’s own speech bubbles, one for each person, each with its tight corner towards its owner. It is the split screen, drawn as a sign.",
    watch: "Speech bubbles are common among chat and translation apps, so the two colours have to do the recognizing.",
    app: "Fits the app as it is: the mint and the dark green are already its colours. Only the yellow is new.",
    ground: "#00352F",
    mark: turned(bubble("#FFC24B")) + bubble("#8CE3D4"),
    font: "Geologica",
    weight: 700,
    ink: "#F2FBF8",
    banner: `
      <div class="b top">¿Dónde está la estación?</div>
      <div class="b bottom">Where is the station?</div>
      <style>
        .b { position:absolute; height:196px; padding:0 64px; display:flex; align-items:center; white-space:nowrap;
             font-size:62px; letter-spacing:-.025em; border-radius:98px 98px 98px 18px; color:#00352F }
        .bottom { background:#8CE3D4; left:156px; top:262px }
        .top { background:#FFC24B; right:68px; top:42px; transform:rotate(180deg) }
      </style>`,
  },
  {
    id: "2-open-and-close",
    name: "Open and close",
    idea: "A quotation opened by one person and closed by the other. An opening mark turned upside down is a closing one, so the icon is one shape used twice.",
    watch: "Quotation marks can suggest a book or a quotes app until people see the name.",
    app: "The app’s green theme would have to change to coral and plum.",
    ground: "#FF6F59",
    mark: quote("#FFFFFF") + turned(quote("#3A0A1E")),
    font: "Sofia Sans Extra Condensed",
    weight: 900,
    ink: "#3A0A1E",
    banner: `
      <svg class="q" style="left:150px;top:52px" viewBox="90 100 230 155">${quote("#FFFFFF")}</svg>
      <svg class="q" style="right:150px;bottom:52px" viewBox="192 257 230 155">${turned(quote("#3A0A1E"))}</svg>
      <div class="w" style="left:392px;top:22px;color:#fff">Hola</div>
      <div class="w" style="right:392px;bottom:34px;color:#3A0A1E">Hello</div>
      <style>
        .q { position:absolute; width:206px; height:140px }
        .w { position:absolute; font-size:246px; line-height:.92; letter-spacing:-.02em }
      </style>`,
  },
  {
    id: "3-taking-turns",
    name: "Taking turns",
    idea: "Two half discs that slide along the line between two people: one talks, the other listens, then they swap.",
    watch: "The most abstract of the four. It says nothing about language on its own.",
    app: "The app’s green theme would have to change to yellow and navy. Google Translate and DeepL are blue, so yellow stands out beside them.",
    ground: "#FFC24B",
    mark: half("#14213A") + turned(half("#FFFFFF")),
    font: "Unbounded",
    weight: 700,
    ink: "#14213A",
    banner: `
      <div class="h up"><span>Ciao</span></div>
      <div class="h down"><span>Ahoj</span></div>
      <style>
        .h { position:absolute; width:620px; height:238px; overflow:hidden; font-size:112px; line-height:1; letter-spacing:-.04em; text-align:center }
        .h::before { content:""; position:absolute; left:0; width:620px; height:620px; border-radius:50% }
        .h span { position:absolute; left:0; right:0 }
        .up { left:140px; top:0; color:#14213A } .up::before { top:0; background:#fff } .up span { bottom:40px }
        .down { right:140px; bottom:0; color:#FFC24B } .down::before { bottom:0; background:#14213A } .down span { top:28px }
      </style>`,
  },
  {
    id: "4-shared-t",
    name: "Shared t",
    idea: "A letter t for each reader, joined at the crossbar, which is the table between them. Turn the phone and it is still a t.",
    watch: "Next to the name Tradai it can read as a currency sign, and search results for the name are already full of trading apps.",
    app: "The app’s green theme would have to change to indigo.",
    ground: "#2B2A6B",
    mark: hook("#FFB3A3") + turned(hook("#B9C4FF")) + '<path stroke="#FFFFFF" stroke-width="74" d="M152 256 H360"/>',
    font: "Wix Madefor Display",
    weight: 800,
    ink: "#FFFFFF",
    banner: `
      <div class="bar"></div>
      <div class="r t">Hallo &nbsp;Привіт &nbsp;Hola</div>
      <div class="r u">Bon dia &nbsp;Hello &nbsp;Ciao</div>
      <style>
        .bar { position:absolute; left:0; right:0; top:222px; height:56px; background:#fff }
        .r { position:absolute; left:0; right:0; text-align:center; white-space:nowrap; font-size:104px; line-height:1; letter-spacing:-.035em }
        .t { bottom:318px; color:#B9C4FF; transform:rotate(180deg) }
        .u { top:318px; color:#FFB3A3 }
      </style>`,
  },
];

// The direction the Google Play images use.
const chosen = directions[0];

const screens = [
  { shot: "03-handed-over", ground: "#00352F", ink: "#F2FBF8", text: "Face to face, each in your own language", facing: "Cara a cara, cada uno en su idioma" },
  { shot: "08-packs", ground: "#8CE3D4", ink: "#00352F", text: "Download once, then no internet needed" },
  { shot: "04-hearing", ground: "#00352F", ink: "#F2FBF8", text: "One tap, then it goes back and forth" },
  { shot: "21-automatic-hearing", ground: "#FFC24B", ink: "#00352F", text: "Mix up to three languages, hands-free" },
  { shot: "13-link-talking", ground: "#00352F", ink: "#F2FBF8", text: "Link two phones and talk in headphones" },
  { shot: "07-picker", ground: "#8CE3D4", ink: "#00352F", text: "Ten languages, in any pair" },
];

// --- Drawing ---

const work = mkdtempSync(join(tmpdir(), "tradai-store-"));
const svg = (d, size = 512) => `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 512 512"><rect width="512" height="512" fill="${d.ground}"/>${d.mark}</svg>\n`;
const fontLink = (d) => `<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=${d.font.replaceAll(" ", "+")}:wght@${d.weight}&display=block">`;

function shoot(name, width, height, body, d) {
  const page = join(work, "page.html");
  writeFileSync(page, `<!doctype html><meta charset="utf-8">${fontLink(d)}
<style>*{margin:0}body{width:${width}px;height:${height}px;overflow:hidden;position:relative;background:${d.ground};font-family:"${d.font}",sans-serif;font-weight:${d.weight}}</style>${body}`);
  const file = join(OUT, name);
  mkdirSync(dirname(file), { recursive: true });
  execFileSync(CHROME, ["--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1", "--allow-file-access-from-files",
    "--virtual-time-budget=8000", `--window-size=${width},${height}`, `--screenshot=${file}`, `file://${page}`], { stdio: "ignore" });
  console.log(`store/${name}`);
}

for (const d of directions) {
  mkdirSync(join(OUT, "brand", d.id), { recursive: true });
  writeFileSync(join(OUT, "brand", d.id, "icon.svg"), svg(d));
  shoot(`brand/${d.id}/icon-512.png`, 512, 512, svg(d), d);
  shoot(`brand/${d.id}/banner-1024x500.png`, 1024, 500, d.banner, d);
}

shoot("play/icon-512.png", 512, 512, svg(chosen), chosen);
shoot("play/feature-graphic-1024x500.png", 1024, 500, chosen.banner, chosen);
screens.forEach((s, i) => {
  const image = `data:image/png;base64,${readFileSync(join(shots, `${s.shot}.png`)).toString("base64")}`;
  const width = s.facing ? 612 : 700;
  const body = `
    <h1>${s.text}</h1>
    <img src="${image}">
    ${s.facing ? `<h1 class="facing" lang="es">${s.facing}</h1>` : ""}
    <style>
      body { color:${s.ink}; display:flex; flex-direction:column; align-items:center; justify-content:space-between; padding:${s.facing ? "60px 0" : "76px 0 70px"}; box-sizing:border-box }
      h1 { font-size:${s.facing ? 70 : 80}px; font-weight:inherit; line-height:1.12; letter-spacing:-.03em; text-align:center; text-wrap:balance; width:920px }
      .facing { transform:rotate(180deg); color:#FFC24B }
      img { width:${width}px; border-radius:52px; border:12px solid #060A09; background:#060A09 }
    </style>`;
  shoot(`play/phone-${i + 1}.png`, 1080, 1920, body, { ...chosen, ground: s.ground });
});

// --- The proposals page ---

const icon = (d, size, radius, extra = "") =>
  `<span class="i" style="width:${size}px;height:${size}px;border-radius:${radius}${extra}"><svg viewBox="0 0 512 512" aria-hidden="true"><rect width="512" height="512" fill="${d.ground}"/>${d.mark}</svg></span>`;
const themed = (d, tile, ink) =>
  `<span class="i" style="width:56px;height:56px;border-radius:50%"><svg viewBox="0 0 512 512" aria-hidden="true"><rect width="512" height="512" fill="${tile}"/>${d.mark.replace(/#[0-9A-F]{6}/g, ink)}</svg></span>`;
const swatches = (d) => [...new Set([d.ground, ...d.mark.match(/#[0-9A-F]{6}/g)])];
const section = (d, i) => `
<section style="--ground:${d.ground};--ink:${d.ink};font-family:'${d.font}',sans-serif;font-size:${/Condensed/.test(d.font) ? 24 : 17}px;line-height:${/Condensed/.test(d.font) ? 1.3 : 1.5}">
  <div class="in">
    <div class="lock">${icon(d, 176, "39px", ";box-shadow:0 0 0 2px color-mix(in srgb, var(--ink) 22%, transparent)")}<div><p class="word" style="font-weight:${d.weight}">Tradai</p><p class="langs">Hello, Bon dia, Привіт, Ďakujem</p></div></div>
    <div class="text">
      <h2 style="font-weight:${d.weight}">${i + 1}. ${d.name}</h2>
      <p>${d.idea}</p>
      <p><b>Watch out:</b> ${d.watch}</p>
      <p><b>In the app:</b> ${d.app}</p>
    </div>
    <div class="use">
      <div class="shelf light">${icon(d, 56, "50%")}${icon(d, 56, "16px")}${icon(d, 36, "50%")}${icon(d, 24, "6px")}${themed(d, "#D5E3E0", "#22403B")}</div>
      <div class="shelf dark">${icon(d, 56, "50%")}${icon(d, 56, "16px")}${icon(d, 36, "50%")}${icon(d, 24, "6px")}${themed(d, "#22403B", "#D5E3E0")}</div>
      <ul>${swatches(d).map((c) => `<li><i style="background:${c}"></i>${c}</li>`).join("")}<li>${d.font}</li></ul>
    </div>
    <img src="${d.id}/banner-1024x500.png" width="1024" height="500" alt="Banner of proposal ${i + 1}, ${d.name}">
  </div>
</section>`;
writeFileSync(join(OUT, "brand", "index.html"), `<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Tradai brand proposals</title>
${directions.map((d) => fontLink(d).replace(`@${d.weight}&`, `@400;${d.weight}&`)).join("\n")}
<style>
  * { margin:0; box-sizing:border-box }
  body { background:#fff; color:#111; font:17px/1.5 Geologica, sans-serif }
  header, .in { max-width:1080px; margin:0 auto; padding:56px 28px }
  header { display:grid; gap:14px; justify-items:start }
  h1 { font-size:clamp(32px, 5vw, 52px); line-height:1.08; letter-spacing:-.03em; text-wrap:balance }
  header p { max-width:62ch }
  button { font:inherit; font-weight:700; padding:12px 22px; border:0; border-radius:28px 28px 28px 6px; background:#00352F; color:#F2FBF8; cursor:pointer }
  button:focus-visible { outline:3px solid #FFC24B; outline-offset:3px }
  section { background:var(--ground); color:var(--ink) }
  .in { display:grid; grid-template-columns:1fr 1fr; gap:36px 48px; align-items:center }
  .lock { display:flex; gap:26px; align-items:center } .lock div { min-width:0 }
  .word { font-size:64px; line-height:1; letter-spacing:-.035em }
  .langs { margin-top:12px }
  h2 { font-size:32px; line-height:1.15; letter-spacing:-.02em; margin-bottom:10px }
  .text p + p { margin-top:10px }
  .use { grid-column:1 / -1; display:flex; flex-wrap:wrap; gap:16px }
  .shelf { display:flex; align-items:center; gap:16px; padding:16px 20px; border-radius:20px }
  .light { background:#EEF1F5 } .dark { background:#101418 }
  ul { list-style:none; padding:0; display:flex; flex-wrap:wrap; gap:8px 18px; align-items:center; font-variant-numeric:tabular-nums }
  li { display:flex; align-items:center; gap:8px }
  li i { width:22px; height:22px; border-radius:50%; box-shadow:0 0 0 2px var(--ink) }
  img { grid-column:1 / -1; width:100%; height:auto; border-radius:14px; box-shadow:0 0 0 2px color-mix(in srgb, var(--ink) 22%, transparent) }
  .i { display:block; overflow:hidden; flex:none } .i svg { display:block; width:100%; height:100%; transition:transform .7s cubic-bezier(.6,0,.2,1) }
  .turned .i svg { transform:rotate(180deg) }
  @media (max-width:760px) { .in { grid-template-columns:1fr } .word { font-size:52px } }
  @media (prefers-reduced-motion:reduce) { .i svg { transition:none } }
</style>
<header>
  <h1>Four ways Tradai could look</h1>
  <p>Two people read this app from opposite sides of one phone. So every mark here keeps its shape when you turn it upside down; only the two colours swap places. Every typeface covers all ten languages of the app.</p>
  <button type="button" onclick="document.body.classList.toggle('turned')">Turn the icons around</button>
  <p>Recommended: <b>1, Face to face</b>. It comes from the app’s own screen and needs no new theme. The Google Play images in <a href="../play/">store/play</a> use it.</p>
</header>
${directions.map(section).join("\n")}
</html>
`);
console.log("store/brand/index.html");
rmSync(work, { recursive: true });
