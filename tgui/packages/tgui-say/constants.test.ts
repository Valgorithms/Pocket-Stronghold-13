import { HEIGHTS, linesFor } from './constants';

describe('linesFor', () => {
  it('grows with the text, up to the highest bar', () => {
    expect(linesFor('')).toBe(1);
    expect(linesFor('a'.repeat(60))).toBe(2);
    expect(linesFor('a'.repeat(900))).toBe(HEIGHTS.length);
  });
});
