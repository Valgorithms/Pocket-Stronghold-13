/*
 * The rules of the hammer work, as the game works them out too (dwarfs/code/modules/making/forging.dm). The window
 * only uses them to show at once what a blow did.
 */

export type Result = 'true' | 'good' | 'glance' | 'miss';

export type Work = {
  /** The middle of each spot that wants a blow, from 0 to 1 along the metal. */
  spots: number[];
  /** How wide a spot is. */
  width: number;
  /** The part of its width that counts as the middle, and the width around it where a blow does no harm. */
  true_part: number;
  glance_part: number;
};

/** Where the hammer is after it went so many times along the metal: from 0 to 1 and back. */
export const placeAt = (passes: number) =>
  1 - Math.abs((((passes % 2) + 2) % 2) - 1);

/** Which spot a place is nearest to. */
export const nearestSpot = (place: number, spots: number[]) =>
  spots.reduce(
    (best, spot, i) =>
      Math.abs(spot - place) < Math.abs(spots[best] - place) ? i : best,
    0,
  );

export const resultOf = (place: number, work: Work): Result => {
  const { spots, width, true_part, glance_part } = work;
  const off = Math.abs(spots[nearestSpot(place, spots)] - place);
  const half = width / 2;
  if (off <= half * true_part) {
    return 'true';
  }
  if (off <= half) {
    return 'good';
  }
  return off <= half * glance_part ? 'glance' : 'miss';
};
