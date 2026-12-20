/*
 * Ptero Aurora — génération de la palette Tailwind du panel.
 *
 * Lit tailwind.aurora.json (écrit par `ptero-aurora`) et produit les échelles
 * gray / neutral / primary / blue utilisées par toute l'interface client.
 * Ce fichier est chargé par le bloc ajouté à la fin de tailwind.config.js.
 */
const fs = require('fs');
const path = require('path');

const cfg = JSON.parse(fs.readFileSync(path.join(__dirname, 'tailwind.aurora.json'), 'utf8'));

function hexToHsl(hex) {
    const n = parseInt(hex.replace('#', ''), 16);
    const r = ((n >> 16) & 255) / 255;
    const g = ((n >> 8) & 255) / 255;
    const b = (n & 255) / 255;
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    const l = (max + min) / 2;
    let h = 0;
    let s = 0;
    if (max !== min) {
        const d = max - min;
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
        if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
        else if (max === g) h = (b - r) / d + 2;
        else h = (r - g) / d + 4;
        h *= 60;
    }
    return { h: Math.round(h), s: Math.round(s * 100), l: Math.round(l * 100) };
}

const clamp = (v, lo = 0, hi = 100) => Math.min(hi, Math.max(lo, Math.round(v)));
const hsl = (h, s, l) => `hsl(${h}, ${clamp(s)}%, ${clamp(l)}%)`;

/*
 * Échelle de gris teintée : dans le panel, 900 = barre de navigation,
 * 800 = fond de page, 700 = cartes, 50-300 = textes.
 */
function grayScale(bgHex, surfaceHex, textHex) {
    const bg = hexToHsl(bgHex);
    const sf = hexToHsl(surfaceHex);
    const tx = hexToHsl(textHex);
    const sat = Math.min(bg.s, 40);
    const light = bg.l > 50; // thème clair : on inverse le sens de l'échelle
    const dir = light ? -1 : 1;

    const l900 = clamp(bg.l - 4 * dir, 1, 99);
    const l800 = bg.l;
    const l700 = sf.l;
    const l50 = tx.l;
    // Interpolation de 600 à 50 entre la surface et la couleur du texte
    const steps = [600, 500, 400, 300, 200, 100, 50];
    const from = l700 + 8 * dir;
    const scale = { 900: hsl(bg.h, sat, l900), 800: hsl(bg.h, sat, l800), 700: hsl(sf.h, Math.min(sf.s, 45), l700) };
    steps.forEach((step, i) => {
        const t = i / (steps.length - 1);
        scale[step] = hsl(bg.h, sat * (1 - t * 0.6), from + (l50 - from) * t);
    });
    return scale;
}

/* Échelle d'accent : 500 = la couleur choisie. */
function accentScale(hex) {
    const { h, s, l } = hexToHsl(hex);
    const offsets = { 50: 42, 100: 34, 200: 25, 300: 16, 400: 8, 500: 0, 600: -8, 700: -16, 800: -24, 900: -32 };
    const scale = {};
    for (const [k, off] of Object.entries(offsets)) {
        scale[k] = hsl(h, s, clamp(l + off, 4, 97));
    }
    return scale;
}

const gray = grayScale(cfg.background, cfg.surface, cfg.text);
const accent = accentScale(cfg.accent);
const accent2 = accentScale(cfg.accent2);
const bg = hexToHsl(cfg.background);

module.exports = {
    colors: {
        black: hsl(bg.h, Math.min(bg.s, 40), Math.max(bg.l - 6, 0)),
        gray,
        neutral: gray,
        primary: accent,
        blue: accent,
        cyan: accent2,
    },
};
