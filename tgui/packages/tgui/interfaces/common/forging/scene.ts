/*
 * The picture over the hammer work: the metal on the anvil, the spots that stand proud on it, and the hammer. It is
 * drawn in pixels of its own and shown twice as large. Nothing in it flashes: light only swells and fades slowly.
 */

import { nearestSpot, type Result, type Work } from './rules';
import { type Outline, outlineOf } from './shapes';

export const WIDTH = 288;
export const HEIGHT = 150;

/** The top of the anvil, the line the metal lies along, and the gauge in the anvil's side that shows the spots. */
const TOP_FAR = 62;
const TOP_NEAR = 121;
const LINE = 93;
const GAUGE = 125;
/** The middle of the metal, and the longest it gets. */
const CENTRE = 150;
const LONGEST = 204;

/** How long the hammer takes down, stays there, and takes up again, in milliseconds. */
const DOWN = 80;
const STAY = 50;
const UP = 210;
export const STROKE = DOWN + STAY + UP;

/** How high the hammer hangs over the metal. */
const HANG = 30;

type Colour = [number, number, number];

export type View = Work & {
  shape: string;
  /** How far the piece is, from 0 to 1, and whether it had its shape once already. */
  part: number;
  shaped: boolean;
  /** The metal's own colour, and how hot it is from 0 to 1. */
  color: string;
  heat: number;
  /** How many bad blows it has taken. */
  cracks: number;
  /** The hammer lies beside the metal. */
  resting: boolean;
  /** No spots: the piece is done. */
  done: boolean;
  broken: boolean;
};

type Spark = {
  x: number;
  y: number;
  dx: number;
  dy: number;
  born: number;
  life: number;
  size: number;
};

/** The same number from 0 to 1 every time for the same place. */
const grain = (x: number, y = 0) => {
  const n = Math.sin(x * 127.1 + y * 311.7) * 43758.5453;
  return n - Math.floor(n);
};

/** Grain that changes softly from place to place. */
const mottle = (x: number, y: number) => {
  const x0 = Math.floor(x);
  const y0 = Math.floor(y);
  const px = x - x0;
  const py = y - y0;
  const far = grain(x0, y0) * (1 - px) + grain(x0 + 1, y0) * px;
  const near = grain(x0, y0 + 1) * (1 - px) + grain(x0 + 1, y0 + 1) * px;
  return far * (1 - py) + near * py;
};

const mix = (a: number, b: number, part: number) => a + (b - a) * part;

const blend = (a: Colour, b: Colour, part: number): Colour => [
  mix(a[0], b[0], part),
  mix(a[1], b[1], part),
  mix(a[2], b[2], part),
];

const css = ([r, g, b]: Colour, alpha = 1) =>
  `rgba(${Math.round(r)}, ${Math.round(g)}, ${Math.round(b)}, ${alpha})`;

export const colourOf = (hex: string | null | undefined): Colour => {
  const found = /^#?([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})/i.exec(hex || '');
  return found
    ? [parseInt(found[1], 16), parseInt(found[2], 16), parseInt(found[3], 16)]
    : [142, 138, 134];
};

const GLOW: [number, Colour][] = [
  [0.12, [84, 40, 32]],
  [0.3, [140, 44, 24]],
  [0.55, [204, 74, 26]],
  [0.8, [238, 130, 42]],
  [1, [253, 178, 82]],
];

/** What metal of a colour looks like at a heat from 0 to 1. */
export const hotColour = (metal: Colour, heat: number): Colour => {
  let from: [number, Colour] = [0, blend(metal, [40, 34, 32], 0.3)];
  for (const to of GLOW) {
    if (heat <= to[0]) {
      const glowing = blend(
        from[1],
        to[1],
        (heat - from[0]) / (to[0] - from[0]),
      );
      return blend(glowing, metal, 0.1);
    }
    from = to;
  }
  return blend(from[1], metal, 0.1);
};

const canvas = (width: number, height: number) => {
  const made = document.createElement('canvas');
  made.width = width;
  made.height = height;
  return made;
};

const glow = (
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  size: number,
  flat: number,
  colour: Colour,
  alpha: number,
) => {
  if (alpha <= 0) {
    return;
  }
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(1, flat);
  const light = ctx.createRadialGradient(0, 0, 0, 0, 0, size);
  light.addColorStop(0, css(colour, alpha));
  light.addColorStop(0.45, css(colour, alpha * 0.42));
  light.addColorStop(1, css(colour, 0));
  ctx.fillStyle = light;
  ctx.fillRect(-size, -size, size * 2, size * 2);
  ctx.restore();
};

/** Left and right edge of the anvil's top at a height of the picture. */
const topEdges = (y: number) => {
  const near = (y - TOP_FAR) / (TOP_NEAR - TOP_FAR);
  return [36 - near * 8, 270 + near * 10];
};

/** The horn, which runs out to a point on the left: how far up and down it goes at a place. */
const HORN_TIP = 3;
const HORN_LINE = 95;
const hornHalf = (x: number) =>
  21 * Math.sqrt(Math.max(0, (x - HORN_TIP) / 33)) * (0.55 + (x / 36) * 0.45);

const drawWall = (ctx: CanvasRenderingContext2D) => {
  const wall = ctx.createLinearGradient(0, 0, 0, TOP_FAR + 20);
  wall.addColorStop(0, 'rgb(25, 20, 17)');
  wall.addColorStop(1, 'rgb(34, 27, 22)');
  ctx.fillStyle = wall;
  ctx.fillRect(0, 0, WIDTH, HEIGHT);
  // Rough courses of stone, hardly darker between than on them.
  for (let row = 0; row < 6; row++) {
    const y = row * 13 - 4;
    let x = -8 - grain(row, 3) * 24;
    while (x < WIDTH) {
      const long = 24 + Math.round(grain(x, row) * 22);
      const tone = grain(row, x) * 0.05;
      ctx.fillStyle = `rgba(214, 178, 140, ${0.015 + tone})`;
      ctx.fillRect(Math.round(x) + 1, y + 1, long - 1, 12);
      x += long;
    }
  }
};

const drawForge = (ctx: CanvasRenderingContext2D) => {
  // The hood, the opening and the coals in it.
  ctx.fillStyle = 'rgb(43, 35, 30)';
  ctx.fillRect(4, 0, 62, 66);
  ctx.fillStyle = 'rgb(52, 43, 36)';
  ctx.fillRect(4, 0, 62, 2);
  ctx.fillRect(4, 0, 1, 66);
  ctx.fillStyle = 'rgb(16, 10, 8)';
  for (let x = 0; x < 46; x++) {
    const off = Math.abs(x - 22.5) / 23;
    const up = Math.round(Math.sqrt(1 - off * off) * 15);
    ctx.fillRect(12 + x, 27 - up, 1, 40 + up);
  }
  glow(ctx, 35, 50, 34, 0.9, [214, 92, 30], 0.75);
  for (let i = 0; i < 74; i++) {
    const x = 13 + Math.floor(grain(i, 1) * 42);
    const y = 46 + Math.floor(grain(i, 2) * 17);
    const warm = grain(i, 5) * (1 - Math.abs(x - 34) / 34);
    ctx.fillStyle = css(blend([58, 22, 14], [236, 122, 42], warm));
    ctx.fillRect(x, y, 3, 2);
  }
};

const drawTools = (ctx: CanvasRenderingContext2D) => {
  const rect = (colour: string, x: number, y: number, w: number, h: number) => {
    ctx.fillStyle = colour;
    ctx.fillRect(x, y, w, h);
  };
  const iron = 'rgb(62, 56, 52)';
  const lit = 'rgb(84, 74, 66)';
  const wood = 'rgb(68, 47, 32)';
  // A rail with tools on it.
  rect(wood, 92, 9, 104, 4);
  rect('rgb(86, 60, 41)', 92, 9, 104, 1);
  // Tongs
  rect(iron, 104, 11, 2, 26);
  rect(iron, 110, 11, 2, 26);
  rect(lit, 104, 11, 1, 26);
  rect(iron, 106, 37, 4, 3);
  rect(iron, 104, 40, 2, 7);
  rect(iron, 110, 40, 2, 7);
  // A small hammer
  rect(wood, 131, 15, 3, 24);
  rect(iron, 125, 12, 15, 7);
  rect(lit, 125, 12, 15, 1);
  // A file and two chisels
  rect(wood, 154, 11, 4, 9);
  rect(iron, 154, 20, 4, 19);
  rect(lit, 154, 20, 1, 19);
  rect(iron, 168, 12, 3, 17);
  rect(lit, 168, 12, 1, 17);
  rect(iron, 180, 12, 3, 13);
  rect(lit, 180, 12, 1, 13);
  // The water butt
  for (let y = 0; y < 48; y++) {
    const belly = Math.round(Math.sin(((y + 8) / 60) * Math.PI) * 4);
    for (let x = -21 - belly; x < 21 + belly; x++) {
      const round = 1 - ((x + 6) / 28) ** 2 * 0.5;
      const hoop = y === 9 || y === 10 || y === 33 || y === 34;
      const base: Colour = hoop ? [66, 58, 52] : [84, 57, 37];
      const stave = grain(Math.floor((x + 60) / 6), 9) * 0.12;
      ctx.fillStyle = css(
        blend([12, 9, 7], base, Math.max(0.1, round - stave)),
      );
      ctx.fillRect(248 + x, 24 + y, 1, 1);
    }
  }
  for (let x = -22; x < 23; x++) {
    const up = Math.round(Math.sqrt(1 - (x / 23) ** 2) * 5);
    ctx.fillStyle = 'rgb(98, 69, 46)';
    ctx.fillRect(248 + x, 24 - up, 1, up * 2);
    const inside = Math.sqrt(Math.max(0, 1 - (x / 20) ** 2)) * 4;
    ctx.fillStyle = 'rgb(38, 54, 62)';
    ctx.fillRect(248 + x, 24 - Math.round(inside), 1, Math.round(inside * 2));
  }
  ctx.fillStyle = 'rgb(66, 84, 90)';
  ctx.fillRect(238, 22, 9, 1);
  ctx.fillRect(250, 25, 7, 1);
};

const drawAnvil = (ctx: CanvasRenderingContext2D) => {
  // The body under the top, cut off by the edge of the picture.
  for (let y = TOP_NEAR; y < HEIGHT; y++) {
    const down = y - TOP_NEAR;
    const [left, right] = topEdges(TOP_NEAR);
    const waist = Math.max(0, down - 13);
    const from = Math.round(left + (down > 12 ? 20 + waist * 2.6 : down * 0.3));
    const to = Math.round(right - (down > 12 ? 16 + waist * 2.2 : 0));
    const side = ctx.createLinearGradient(from, 0, to, 0);
    const dark = down > 12 ? 0.62 - waist * 0.012 : 1 - down * 0.012;
    side.addColorStop(0, css([86 * dark, 76 * dark, 69 * dark]));
    side.addColorStop(0.35, css([70 * dark, 65 * dark, 62 * dark]));
    side.addColorStop(1, css([44 * dark, 42 * dark, 42 * dark]));
    ctx.fillStyle = side;
    ctx.fillRect(from, y, to - from, 1);
  }
  for (let x = HORN_TIP; x < 36; x++) {
    const half = hornHalf(x);
    for (
      let y = Math.round(HORN_LINE - half);
      y < HORN_LINE + half * 1.15;
      y++
    ) {
      const round = (y - HORN_LINE + half) / (half * 2.15);
      const light =
        104 - Math.max(0, round - 0.3) * 86 + (grain(x, y) - 0.5) * 3;
      ctx.fillStyle = css([light * 1.03, light * 0.95, light * 0.9]);
      ctx.fillRect(x, y, 1, 1);
    }
  }
  for (let y = TOP_FAR; y < TOP_NEAR; y++) {
    const [left, right] = topEdges(y);
    const near = (y - TOP_FAR) / (TOP_NEAR - TOP_FAR);
    for (let x = Math.round(left); x < right; x++) {
      const across = (x - left) / (right - left);
      const worn = (mottle(x / 9, y / 4) - 0.5) * 7 + (grain(x, y) - 0.5) * 3;
      const light = 96 - across * 26 + near * 8 + worn;
      ctx.fillStyle = css([light * 1.02, light * 0.96, light * 0.92]);
      ctx.fillRect(x, y, 1, 1);
    }
  }
  // Light along the edges.
  const [left, right] = topEdges(TOP_NEAR - 1);
  ctx.fillStyle = 'rgb(138, 127, 117)';
  ctx.fillRect(Math.round(left) + 2, TOP_NEAR - 1, right - left - 2, 1);
  const [back, end] = topEdges(TOP_FAR);
  ctx.fillStyle = 'rgb(112, 103, 95)';
  ctx.fillRect(Math.round(back), TOP_FAR, end - back, 1);
  for (let y = TOP_FAR; y < TOP_NEAR; y++) {
    ctx.fillStyle = 'rgb(128, 117, 107)';
    ctx.fillRect(Math.round(topEdges(y)[0]), y, 1, 1);
  }
  // The hole for the tools that are set into an anvil.
  ctx.fillStyle = 'rgb(28, 25, 24)';
  ctx.fillRect(259, 106, 8, 5);
  ctx.fillStyle = 'rgb(122, 112, 104)';
  ctx.fillRect(259, 111, 8, 1);
};

/** The hammer around the middle of its face: x to the right along the handle, y down. */
const hammerAt = (x: number, y: number): Colour | null => {
  if (x > -10 && x < 10 && y > -23 && y <= 0) {
    const peen = y < -17 ? (-17 - y) * 0.9 : 0;
    const chamfer = y > -2 ? (y + 2) * 0.7 : 0;
    if (Math.abs(x) > 9.5 - peen - chamfer) {
      return null;
    }
    const round = 1 - ((x + 4) / 15) ** 2 * 0.75;
    let light = 0.55 + round * 0.55;
    if (y > -5 || y < -16) {
      light *= 1.12;
    } else if (y > -6 || y < -15) {
      light *= 0.82;
    }
    return [118 * light, 113 * light, 112 * light];
  }
  // The end of the handle that shows on the other side of the head.
  if (x <= -10 && x > -13 && y > -14 && y < -8) {
    return [136, 98, 62];
  }
  if (x >= 10 && x < 72) {
    const thick = 2.3 + Math.max(0, x - 30) * 0.028;
    const off = y + 11 - Math.sin((x - 10) / 20) * 0.6;
    if (Math.abs(off) > thick) {
      return null;
    }
    const light = off < -thick + 1.2 ? 1.16 : off > thick - 1.4 ? 0.7 : 0.95;
    const wood = light + (mottle(x / 7, off) - 0.5) * 0.16;
    return x > 48 && x < 68
      ? [92 * wood, 60 * wood, 42 * wood]
      : [146 * wood, 104 * wood, 66 * wood];
  }
  return null;
};

const HAMMER_WIDTH = 100;
const HAMMER_HEIGHT = 74;
const HAMMER_X = 22;
const HAMMER_Y = 56;

/** The hammer turned about its face by an angle, drawn once for each angle. */
const hammerPictures = new Map<number, HTMLCanvasElement>();

const hammerPicture = (degrees: number) => {
  const kept = hammerPictures.get(degrees);
  if (kept) {
    return kept;
  }
  const made = canvas(HAMMER_WIDTH, HAMMER_HEIGHT);
  const ctx = made.getContext('2d')!;
  const turn = (degrees * Math.PI) / 180;
  const solid = (px: number, py: number) => {
    const x = px + 0.5 - HAMMER_X;
    const y = py + 0.5 - HAMMER_Y;
    return hammerAt(
      x * Math.cos(turn) + y * Math.sin(turn),
      y * Math.cos(turn) - x * Math.sin(turn),
    );
  };
  for (let y = 0; y < HAMMER_HEIGHT; y++) {
    for (let x = 0; x < HAMMER_WIDTH; x++) {
      const colour = solid(x, y);
      if (colour) {
        ctx.fillStyle = css(colour);
        ctx.fillRect(x, y, 1, 1);
      } else if (
        solid(x - 1, y) ||
        solid(x + 1, y) ||
        solid(x, y - 1) ||
        solid(x, y + 1)
      ) {
        ctx.fillStyle = 'rgba(14, 10, 8, 0.85)';
        ctx.fillRect(x, y, 1, 1);
      }
    }
  }
  hammerPictures.set(degrees, made);
  return made;
};

const CUTS = [0, 0.19, 0.4, 0.62, 0.8, 1];

export class Scene {
  private readonly back = canvas(WIDTH, HEIGHT);
  private readonly metal = canvas(WIDTH, HEIGHT);
  private view: View;
  /** What is shown now of the values that change softly. */
  private part: number;
  private heat: number;
  /** How far each spot stands out, from 0 to 1. */
  private lumps = new Map<number, number>();
  /** A spot that was struck, until the game says where the next one is. */
  private struck: { spot: number; until: number } | null = null;
  private stroke: { place: number; from: number } | null = null;
  /** The blow on its way down, and the spot it was meant for. */
  private landing: { place: number; result: Result; spot: number } | null =
    null;
  private sparks: Spark[] = [];
  private crackPlaces: number[] = [];
  private brokenAt = 0;
  private then = 0;

  /** calm is without sparks, and with a light that stays as it is. */
  constructor(
    view: View,
    private readonly calm = false,
  ) {
    this.view = view;
    this.part = view.shaped ? 1 : view.part;
    this.heat = view.heat;
    for (const spot of view.spots) {
      this.lumps.set(spot, 1);
    }
    const ctx = this.back.getContext('2d')!;
    drawWall(ctx);
    drawTools(ctx);
    drawForge(ctx);
    drawAnvil(ctx);
  }

  set(view: View) {
    this.view = view;
  }

  /** The hammer comes down on a place. */
  strike(place: number, result: Result, now: number) {
    this.stroke = { place, from: now };
    // The game may have moved the spot by the time the hammer lands.
    const { spots } = this.view;
    this.landing = { place, result, spot: spots[nearestSpot(place, spots)] };
  }

  /** Where a place along the metal is in the picture. */
  x(place: number) {
    const long = this.outline().length * LONGEST;
    return CENTRE + (place - 0.5) * long;
  }

  private outline(): Outline {
    return outlineOf(this.view.shape, this.part);
  }

  draw(ctx: CanvasRenderingContext2D, place: number, now: number) {
    const { view } = this;
    const passed = Math.min(now - (this.then || now), 100);
    this.then = now;
    this.settle(passed, now);

    ctx.drawImage(this.back, 0, 0);
    const swell = this.calm ? 0.5 : 0.5 + Math.sin(now / 1900) * 0.5;
    glow(ctx, 35, 50, 74, 0.8, [226, 112, 40], 0.13 + swell * 0.05);
    const outline = this.outline();
    const warm = hotColour(colourOf(view.color), this.heat);
    glow(ctx, CENTRE, LINE, 138, 0.42, warm, this.heat * 0.42);

    this.drawMetal(outline);
    if (view.broken) {
      this.drawPieces(ctx, now);
    } else {
      ctx.drawImage(this.metal, 0, 0);
    }
    if (!view.done && !view.broken) {
      this.drawGauge(ctx, outline, place);
    }
    this.drawHammer(ctx, outline, place, now);
    this.drawSparks(ctx, passed, now);
  }

  /** Brings everything that changes softly a little nearer to how things are. */
  private settle(passed: number, now: number) {
    const { view } = this;
    const near = 1 - Math.exp(-passed / 160);
    const part = view.shaped || view.done ? 1 : view.part;
    this.part += (part - this.part) * near;
    this.heat += (view.heat - this.heat) * (1 - Math.exp(-passed / 700));

    if (this.landing && this.stroke && now - this.stroke.from >= DOWN) {
      const { place, result, spot } = this.landing;
      this.landing = null;
      if (result === 'true' || result === 'good') {
        this.struck = { spot, until: now + 1200 };
      }
      if (result === 'miss') {
        this.crackPlaces.push(place);
      }
      if (!this.calm && this.heat > 0.05 && result !== 'miss') {
        this.scatter(
          place,
          result === 'true' ? 13 : result === 'good' ? 7 : 3,
          now,
        );
      }
    }
    while (this.crackPlaces.length < view.cracks) {
      this.crackPlaces.push(0.12 + grain(this.crackPlaces.length, 17) * 0.76);
    }
    if (
      view.cracks < this.crackPlaces.length &&
      !this.landing &&
      !this.stroke
    ) {
      this.crackPlaces.length = view.cracks;
    }
    if (view.broken && !this.brokenAt) {
      this.brokenAt = now;
    }

    const wanted = view.done || view.broken ? [] : view.spots;
    for (const spot of wanted) {
      if (!this.lumps.has(spot)) {
        this.lumps.set(spot, 0);
      }
    }
    if (this.struck && now > this.struck.until) {
      this.struck = null;
    }
    this.lumps.forEach((out, spot) => {
      const stays = wanted.includes(spot) && this.struck?.spot !== spot;
      const next = out + (stays ? passed / 320 : -passed / 110);
      if (next <= 0 && !wanted.includes(spot)) {
        this.lumps.delete(spot);
      } else {
        this.lumps.set(spot, Math.min(Math.max(next, 0), 1));
      }
    });
  }

  private scatter(place: number, count: number, now: number) {
    const x = this.x(place);
    for (let i = 0; i < count; i++) {
      const way = -Math.PI * (0.08 + Math.random() * 0.84);
      const speed = 35 + Math.random() * 65;
      this.sparks.push({
        x,
        y: LINE - 6,
        dx: Math.cos(way) * speed * 1.3,
        dy: Math.sin(way) * speed,
        born: now,
        life: 320 + Math.random() * 380,
        size: Math.random() < 0.3 ? 2 : 1,
      });
    }
  }

  private drawSparks(
    ctx: CanvasRenderingContext2D,
    passed: number,
    now: number,
  ) {
    this.sparks = this.sparks.filter(({ born, life }) => now - born < life);
    for (const spark of this.sparks) {
      const age = (now - spark.born) / spark.life;
      spark.dy += (passed / 1000) * 190;
      spark.x += (spark.dx * passed) / 1000;
      spark.y += (spark.dy * passed) / 1000;
      ctx.fillStyle = css(
        blend([255, 206, 122], [178, 58, 24], age),
        Math.min(1, (1 - age) * 1.6),
      );
      ctx.fillRect(
        Math.round(spark.x),
        Math.round(spark.y),
        spark.size,
        spark.size,
      );
    }
  }

  /** The metal with its spots, cracks and shadow, on a sheet of its own. */
  private drawMetal(outline: Outline) {
    const { view } = this;
    const ctx = this.metal.getContext('2d')!;
    const picture = ctx.createImageData(WIDTH, HEIGHT);
    const put = (
      x: number,
      y: number,
      colour: Colour,
      light: number,
      alpha = 255,
    ) => {
      if (y < 0 || y >= HEIGHT) {
        return;
      }
      const at = (y * WIDTH + x) * 4;
      picture.data[at] = Math.min(255, colour[0] * light);
      picture.data[at + 1] = Math.min(255, colour[1] * light);
      picture.data[at + 2] = Math.min(255, colour[2] * light);
      picture.data[at + 3] = alpha;
    };
    const long = outline.length * LONGEST;
    const left = Math.round(CENTRE - long / 2);
    const right = Math.round(CENTRE + long / 2);
    const own = colourOf(view.color);
    const colour = hotColour(own, this.heat);
    const cooler = hotColour(own, this.heat * 0.72);
    const bright = blend(colour, [255, 232, 178], 0.35 + this.heat * 0.4);
    const SHADOW: Colour = [16, 11, 9];

    for (let x = left; x < right; x++) {
      const at = (x + 0.5 - left) / long;
      const slice = outline.slice(at);
      const { up, across, core } = this.swelling(at);
      const high = Math.round(slice.high * 0.75 + up * 4);
      const far = Math.round(LINE + slice.far - up) - high;
      const near = Math.max(Math.round(LINE + slice.near + up) - high, far + 1);
      const hole = slice.holeNear - slice.holeFar > 1;
      const holeFar = Math.round(LINE + slice.holeFar) - high;
      const holeNear = Math.round(LINE + slice.holeNear) - high;
      const half = (near - far) / 2;
      const middle = (near + far) / 2;
      const ends = Math.min(1, Math.min(at, 1 - at) * 7);
      for (let y = far; y < near; y++) {
        if (hole && y >= holeFar && y < holeNear) {
          // Through the hole one sees its far wall, and the anvil.
          if (y < holeFar + high) {
            put(x, y, cooler, 0.5);
          } else {
            put(x, y, SHADOW, 1, 120);
          }
          continue;
        }
        const edge = Math.min(y - far, near - 1 - y);
        const inside = Math.min(1, (edge + 1) / Math.min(6, half + 1)) * ends;
        const worked =
          (mottle(x / 7, y / 3.5) - 0.5) * 0.14 + (grain(x, y) - 0.5) * 0.05;
        let light = 0.94 + inside * 0.12 + worked;
        if (y === far) {
          light += 0.2;
        } else if (y === near - 1) {
          light += 0.07;
        }
        if (slice.bowl) {
          // Hollow: the light falls on its near side, and the far side lies in its own shadow.
          const deep = Math.max(0, 1 - ((y - middle) / half / 0.82) ** 2);
          const sunk = Math.min(1, deep * 3) * slice.bowl;
          light +=
            sunk * (((y - middle) / half) * 0.26 + (at - 0.5) * 0.12 - 0.08);
        }
        if (slice.ridge > 0) {
          light += (y < middle ? 0.08 : -0.1) * slice.ridge;
        } else if (slice.ridge < 0 && Math.abs(y - middle) < 1.6) {
          light += 0.3 * slice.ridge;
        }
        // A spot that wants a blow is thicker than the rest, and hottest where the blow does the most.
        light += up * 0.05 - across * 0.13;
        const spot = blend(cooler, bright, 0.35 + core * 0.65);
        put(x, y, blend(blend(cooler, colour, inside), spot, up), light);
      }
      if (hole && holeNear > holeFar) {
        put(x, Math.min(holeNear, near - 1), colour, 1.18);
      }
      for (let y = near; y < near + high; y++) {
        put(
          x,
          y,
          blend(cooler, bright, core * 0.35),
          0.66 - ((y - near) / high) * 0.2 - across * 0.08,
        );
      }
      for (let i = 0; i < 3; i++) {
        put(x, near + high + i, SHADOW, 1, 130 - i * 40);
      }
    }

    this.drawCracks(put, outline, left, long);
    ctx.putImageData(picture, 0, 0);
  }

  /** Whether the metal stands proud at a place: how much, how far along the spot, and how near its middle. */
  private swelling(at: number) {
    const { width, true_part } = this.view;
    const found = { up: 0, across: 0, core: 0 };
    this.lumps.forEach((out, spot) => {
      const across = (at - spot) / (width / 2);
      if (Math.abs(across) < 1.25 && out > found.up) {
        found.up = out * Math.cos((across / 1.25) * (Math.PI / 2)) ** 1.2;
        found.across = across * out;
        found.core =
          out * Math.min(1, Math.max(0, 1.5 - Math.abs(across) / true_part));
      }
    });
    return found;
  }

  private drawCracks(
    put: (x: number, y: number, c: Colour, light: number) => void,
    outline: Outline,
    left: number,
    long: number,
  ) {
    const DARK: Colour = [38, 16, 12];
    this.crackPlaces.forEach((place, i) => {
      const slice = outline.slice(place);
      const high = Math.round(slice.high * 0.75);
      const near = Math.round(LINE + slice.near) - high;
      const far = Math.round(LINE + slice.far) - high;
      const deep = Math.max(4, (near - far) * (0.6 + grain(i, 4) * 0.3));
      let x = Math.round(left + place * long);
      for (let down = 0; down < deep + high; down++) {
        const y = near + high - 1 - down;
        put(x, y, DARK, 1);
        if (down > high && down < deep * 0.6) {
          put(x + 1, y, DARK, 1.7);
        }
        const step = grain(i * 7 + down, 11);
        x += step < 0.3 ? -1 : step > 0.7 ? 1 : 0;
      }
    });
  }

  /** The metal in pieces, after one bad blow too many. */
  private drawPieces(ctx: CanvasRenderingContext2D, now: number) {
    const long = this.outline().length * LONGEST;
    const left = CENTRE - long / 2;
    const apart = 1 - Math.exp(-(now - this.brokenAt) / 170);
    for (let i = 1; i < CUTS.length; i++) {
      const dx = Math.round((i - 3) * 7 * apart);
      const dy = Math.round((grain(i, 8) - 0.35) * 9 * apart);
      // Two rows at a time, so that the broken edges are ragged.
      for (let y = TOP_FAR - 20; y < TOP_NEAR + 6; y += 2) {
        const ragged = (cut: number) =>
          cut === 0 || cut === CUTS.length - 1
            ? 0
            : Math.round((mottle(y / 3, cut * 5) - 0.5) * 9);
        const from = Math.round(left + CUTS[i - 1] * long) + ragged(i - 1);
        const to = Math.round(left + CUTS[i] * long) + ragged(i);
        ctx.drawImage(
          this.metal,
          from,
          y,
          to - from,
          2,
          from + dx,
          y + dy,
          to - from,
          2,
        );
      }
    }
  }

  /** The strip in the anvil's side that shows how wide each spot is, and where the hammer is. */
  private drawGauge(
    ctx: CanvasRenderingContext2D,
    outline: Outline,
    place: number,
  ) {
    const { width, true_part } = this.view;
    const long = outline.length * LONGEST;
    const left = CENTRE - long / 2;
    ctx.fillStyle = 'rgb(24, 20, 18)';
    ctx.fillRect(Math.round(left) - 2, GAUGE, Math.round(long) + 4, 6);
    ctx.fillStyle = 'rgb(98, 90, 83)';
    ctx.fillRect(Math.round(left) - 2, GAUGE + 6, Math.round(long) + 4, 1);
    this.lumps.forEach((out, spot) => {
      const band = (size: number, colour: Colour) => {
        const from = Math.round(left + (spot - size / 2) * long);
        const to = Math.round(left + (spot + size / 2) * long);
        ctx.fillStyle = css(colour, out);
        ctx.fillRect(from, GAUGE + 1, Math.max(1, to - from), 4);
      };
      band(width, [158, 112, 48]);
      band(width * true_part, [246, 210, 128]);
    });
    if (!this.view.resting) {
      const x = Math.round(left + place * long);
      ctx.fillStyle = 'rgb(240, 226, 204)';
      ctx.fillRect(x - 1, GAUGE - 1, 2, 8);
      for (let i = 0; i < 4; i++) {
        ctx.fillRect(x - 1 - i, GAUGE + 7 + i, 2 + i * 2, 1);
      }
    }
  }

  private drawHammer(
    ctx: CanvasRenderingContext2D,
    outline: Outline,
    place: number,
    now: number,
  ) {
    const { view } = this;
    if (view.resting || view.done || view.broken) {
      if (!this.stroke) {
        // Laid down at the far end, behind the metal.
        ctx.drawImage(hammerPicture(0), 265 - HAMMER_X, 88 - HAMMER_Y);
        return;
      }
    }
    const at = this.stroke ? this.stroke.place : place;
    const slice = outline.slice(at);
    const top = LINE + (slice.far + slice.near) / 2 - slice.high * 0.75;
    let up = 1;
    if (this.stroke) {
      const since = now - this.stroke.from;
      if (since < DOWN) {
        up = 1 - (since / DOWN) ** 2;
      } else if (since < DOWN + STAY) {
        up = 0;
      } else if (since < STROKE) {
        const back = (since - DOWN - STAY) / UP;
        up = back * back * (3 - 2 * back);
      } else {
        this.stroke = null;
      }
    }
    const long = outline.length * LONGEST;
    const x = CENTRE + (at - 0.5) * long;
    // Its shadow, darker the nearer it comes.
    ctx.fillStyle = `rgba(10, 6, 5, ${mix(0.4, 0.2, up)})`;
    const wide = Math.round(mix(9, 7, up));
    for (let i = -3; i <= 3; i++) {
      const row = Math.round(wide * Math.sqrt(1 - (i / 4) ** 2));
      ctx.fillRect(Math.round(x) - row, Math.round(top) + i, row * 2, 1);
    }
    const turn = Math.round((up * 14) / 2) * 2;
    ctx.drawImage(
      hammerPicture(turn),
      Math.round(x) - HAMMER_X,
      Math.round(top - up * HANG) - HAMMER_Y,
    );
  }
}
