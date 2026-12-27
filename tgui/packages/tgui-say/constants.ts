import { Channel } from './ChannelIterator';

/** The bar's size, in the page's own pixels. It grows with the text. */
export const WIDTH = 440;
export const HEIGHTS = [34, 54, 74] as const;

/** How many letters fit on a line, about. */
export const LINE_LENGTH = 46;

/** What the empty bar says, by channel. */
export const HINTS: Record<Channel, string> = {
  Say: 'What do you say? Tab: whisper',
  Whisper: 'What do you whisper? Tab: do something',
  Me: 'What do you do? Tab: talk to all players',
  OOC: 'To all players, outside the story. Tab: say',
  Admin: 'To the admins',
};

/** The number of lines the bar shows for a text. */
export function linesFor(text: string): number {
  const lines = Math.floor(text.length / LINE_LENGTH) + 1;
  return Math.min(lines, HEIGHTS.length);
}
