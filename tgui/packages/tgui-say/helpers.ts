import { Channel } from './ChannelIterator';
import { HEIGHTS, WIDTH } from './constants';

/** Windows are measured in the screen's pixels, the page in its own. */
function sizeFor(lines: number): string {
  const ratio = window.devicePixelRatio ?? 1;
  const height = HEIGHTS[lines - 1] ?? HEIGHTS[0];
  return `${Math.round(WIDTH * ratio)}x${Math.round(height * ratio)}`;
}

/** Makes the bar as high as its text. */
export function windowSet(lines: number): void {
  const size = sizeFor(lines);
  Byond.winset({ 'tgui_say.browser.size': size, 'tgui_say.size': size });
}

/**
 * Shows the bar and tells the game what it is for. All of it goes in one call,
 * so that the keys reach the bar as soon as it shows.
 */
export function windowOpen(channel: Channel): void {
  const size = sizeFor(1);
  Byond.winset({
    'tgui_say.browser.size': size,
    'tgui_say.size': size,
    'tgui_say.is-visible': true,
    'tgui_say.browser.focus': true,
  });
  Byond.sendMessage('open', { channel });
}

/** Hides the bar and gives the keys back to the map. */
export function windowClose(): void {
  Byond.winset({ 'tgui_say.is-visible': false, 'map.focus': true });
  Byond.sendMessage('close');
}
