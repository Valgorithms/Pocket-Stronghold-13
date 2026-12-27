/*
 * What the metal looks like from above while it is worked: a bar at first, and stroke by stroke more like the thing
 * it becomes. Along the metal places go from 0 to 1, across it they are pixels of the scene.
 */

/** One slice across the metal. */
export type Slice = {
  /** Its far and its near edge, from the middle line of the metal. */
  far: number;
  near: number;
  /** A hole in it, if any. */
  holeFar: number;
  holeNear: number;
  /** How high it stands over the anvil. */
  high: number;
  /** A groove (below 0) or a ridge (above 0) along the middle line. */
  ridge: number;
  /** How hollow it is, from 0 to 1. */
  bowl: number;
};

export type Outline = {
  /** How long the metal is, against the longest it gets. */
  length: number;
  slice: (at: number) => Slice;
};

const clamp = (x: number, from = 0, to = 1) => Math.min(Math.max(x, from), to);

const mix = (a: number, b: number, part: number) => a + (b - a) * part;

/** From 0 to 1 between two places, slow at both ends. */
const rise = (at: number, from: number, to: number) => {
  const part = clamp((at - from) / (to - from));
  return part * part * (3 - 2 * part);
};

/** Half an ellipse over the length: 0 at both ends and 1 in the middle. */
const arch = (at: number, from = 0, to = 1) => {
  const off = ((at - from) / (to - from)) * 2 - 1;
  return Math.sqrt(Math.max(0, 1 - off * off));
};

/** Straight between points given as [place, value]. */
const along = (at: number, points: [number, number][]) => {
  for (let i = 1; i < points.length; i++) {
    const [to, end] = points[i];
    if (at <= to) {
      const [from, start] = points[i - 1];
      return mix(start, end, clamp((at - from) / (to - from || 1)));
    }
  }
  return points[points.length - 1][1];
};

const flat = (
  half: number,
  high: number,
  more: Partial<Slice> = {},
): Slice => ({
  far: -half,
  near: half,
  holeFar: 0,
  holeNear: 0,
  high,
  ridge: 0,
  bowl: 0,
  ...more,
});

/** Round corners of so many hundredths of the length. */
const corners = (at: number, round = 0.03) =>
  Math.sqrt(clamp(1 - (1 - clamp(Math.min(at, 1 - at) / round)) ** 2));

const SHAPES: Record<string, Outline> = {
  bar: {
    length: 0.86,
    slice: (at) => flat(10 * mix(0.8, 1, corners(at)), 10),
  },
  'long blade': {
    length: 1,
    slice: (at) =>
      at < 0.17
        ? flat(3 * corners(at, 0.02), 4)
        : flat(
            along(at, [
              [0.17, 9],
              [0.8, 7],
              [0.92, 5],
              [1, 0.5],
            ]),
            4,
            { ridge: at > 0.2 && at < 0.78 ? -1 : 0 },
          ),
  },
  'short blade': {
    length: 0.86,
    slice: (at) =>
      at < 0.24
        ? flat(3.5 * corners(at, 0.02), 5)
        : flat(
            along(at, [
              [0.24, 11],
              [0.55, 12],
              [0.8, 8],
              [1, 0.5],
            ]),
            5,
            { ridge: rise(at, 0.22, 0.32) },
          ),
  },
  axe: {
    length: 0.84,
    slice: (at) => {
      const flare = rise(at, 0.3, 0.97);
      const eye = arch(at, 0.09, 0.27) * 4;
      return {
        far: -(9 + flare * 10) * corners(at),
        near: (9 + flare * 18) * corners(at),
        holeFar: -eye,
        holeNear: eye,
        high: mix(9, 3, rise(at, 0.3, 1)),
        ridge: 0,
        bowl: 0,
      };
    },
  },
  spade: {
    length: 0.92,
    slice: (at) =>
      at < 0.3
        ? flat(4.5 * corners(at, 0.02), 7, { ridge: -1 })
        : flat(
            21 * rise(at, 0.28, 0.4) * (at < 0.62 ? 1 : arch(at, 0.24, 1)),
            4,
            { ridge: 1 - rise(at, 0.5, 0.8) },
          ),
  },
  pick: {
    length: 1,
    slice: (at) => {
      const bend = (at * 2 - 1) ** 2 * 12 - 5;
      const half = along(at, [
        [0, 1],
        [0.4, 6.5],
        [0.44, 9],
        [0.56, 9],
        [0.6, 6.5],
        [0.95, 3.5],
        [1, 3],
      ]);
      const eye = arch(at, 0.45, 0.55) * 4;
      return {
        far: bend - half,
        near: bend + half,
        holeFar: bend - eye,
        holeNear: bend + eye,
        high: 7,
        ridge: 0,
        bowl: 0,
      };
    },
  },
  block: {
    length: 0.72,
    slice: (at) => {
      const half =
        along(at, [
          [0, 14],
          [0.18, 14],
          [0.24, 11],
          [0.76, 11],
          [0.82, 14],
          [1, 14],
        ]) * mix(0.8, 1, corners(at));
      const eye = arch(at, 0.39, 0.61) * 5;
      return flat(half, 13, { holeFar: -eye, holeNear: eye });
    },
  },
  rod: {
    length: 1,
    slice: (at) => flat(4 * corners(at, 0.02), 6, { ridge: 1 }),
  },
  round: {
    length: 0.74,
    slice: (at) => flat(25 * arch(at), 9, { bowl: 1 }),
  },
  plate: {
    length: 0.84,
    slice: (at) =>
      flat((21 + 3 * Math.cos((at - 0.5) * 9)) * corners(at, 0.09), 4, {
        ridge: 0.7 * arch(at, 0.06, 0.94),
      }),
  },
  ring: {
    length: 0.78,
    slice: (at) => {
      const hole = 13 * arch(at, 0.17, 0.83);
      return flat(25 * arch(at), 7, { holeFar: -hole, holeNear: hole });
    },
  },
};

export const shapeNames = Object.keys(SHAPES);

/** The metal when so much of the work is done, from 0 (still a bar) to 1 (the shape it was worked for). */
export const outlineOf = (shape: string, part: number): Outline => {
  const from = SHAPES.bar;
  const to = SHAPES[shape] || from;
  if (part <= 0 || to === from) {
    return from;
  }
  // Holes are punched and grooves cut last.
  const late = rise(part, 0.55, 1);
  return {
    length: mix(from.length, to.length, part),
    slice: (at) => {
      const a = from.slice(at);
      const b = to.slice(at);
      const middle = (b.holeFar + b.holeNear) / 2;
      return {
        far: mix(a.far, b.far, part),
        near: mix(a.near, b.near, part),
        holeFar: mix(middle, b.holeFar, late),
        holeNear: mix(middle, b.holeNear, late),
        high: mix(a.high, b.high, part),
        ridge: b.ridge * late,
        bowl: b.bowl * rise(part, 0.2, 1),
      };
    },
  };
};
