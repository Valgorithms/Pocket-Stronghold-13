/**
 * @file
 * @copyright 2020 Aleksej Komarov
 * @license MIT
 */

import { createLogger } from 'tgui/logging';

const logger = createLogger('AudioPlayer');

export class AudioPlayer {
  constructor() {
    // Set up the HTMLAudioElement node
    this.node = document.createElement('audio');
    this.node.style.setProperty('display', 'none');
    document.body.appendChild(this.node);
    // Set up other properties
    this.playing = false;
    this.volume = 1;
    this.options = {};
    this.onPlaySubscribers = [];
    this.onStopSubscribers = [];
    // Listen for playback start events
    this.node.addEventListener('canplaythrough', () => {
      logger.log('canplaythrough');
      // Seeking fires canplaythrough again; only the first one starts playback.
      if (this.playing) {
        return;
      }
      this.playing = true;
      this.node.playbackRate = this.options.pitch || 1;
      this.node.currentTime = this.startPosition();
      this.node.volume = this.effectiveVolume();
      this.node.play();
      for (let subscriber of this.onPlaySubscribers) {
        subscriber();
      }
    });
    // Listen for playback stop events
    this.node.addEventListener('ended', () => {
      logger.log('ended');
      this.stop();
    });
    // Listen for playback errors
    this.node.addEventListener('error', (e) => {
      if (this.playing) {
        logger.log('playback error', e.error);
        this.stop();
      }
    });
    // Check every second to stop the playback at the right time
    this.playbackInterval = setInterval(() => {
      if (!this.playing) {
        return;
      }
      const shouldStop =
        this.options.end > 0 && this.node.currentTime >= this.options.end;
      if (shouldStop) {
        this.stop();
      }
    }, 1000);
  }

  destroy() {
    if (!this.node) {
      return;
    }
    this.node.stop();
    document.removeChild(this.node);
    clearInterval(this.playbackInterval);
  }

  play(url, options = {}) {
    if (!this.node) {
      return;
    }
    logger.log('playing', url, options);
    this.stop();
    this.options = options;
    this.url = url;
    this.receivedAt = Date.now();
    this.corrections = 0;
    this.lastCorrection = 0;
    this.node.src = url;
  }

  // Synced tracks (approved music) start at the moment the server named plus
  // the time spent loading, so everyone hears the same part of the track.
  startPosition() {
    const start = this.options.start || 0;
    if (!this.options.sync) {
      return start;
    }
    return start + (Date.now() - this.receivedAt) / 1000;
  }

  // Server position snapshot for a synced track. Like Civ13's radio music,
  // drift over one second is corrected by a seek, at most twice per track and
  // at least 30 seconds apart.
  sync(payload) {
    if (
      !this.node ||
      !this.playing ||
      !this.options.sync ||
      payload?.url !== this.url
    ) {
      return;
    }
    if (typeof payload.gain === 'number') {
      this.options.gain = payload.gain;
      this.node.volume = this.effectiveVolume();
    }
    const drift = this.node.currentTime - payload.elapsed;
    const now = Date.now();
    if (
      Math.abs(drift) <= 1 ||
      this.corrections >= 2 ||
      now - this.lastCorrection < 30000
    ) {
      return;
    }
    logger.log('correcting drift', drift);
    this.corrections += 1;
    this.lastCorrection = now;
    this.node.currentTime = payload.elapsed;
  }

  stop() {
    if (!this.node) {
      return;
    }
    if (this.playing) {
      for (let subscriber of this.onStopSubscribers) {
        subscriber();
      }
    }
    logger.log('stopping');
    this.playing = false;
    this.node.src = '';
  }

  setVolume(volume) {
    if (!this.node) {
      return;
    }
    this.volume = volume;
    this.node.volume = this.effectiveVolume();
  }

  // A music box sends a gain from 0 to 100 that falls with distance; it
  // scales the player's own music volume.
  effectiveVolume() {
    const gain = this.options.gain ?? 100;
    return (this.volume * Math.min(Math.max(gain, 0), 100)) / 100;
  }

  onPlay(subscriber) {
    if (!this.node) {
      return;
    }
    this.onPlaySubscribers.push(subscriber);
  }

  onStop(subscriber) {
    if (!this.node) {
      return;
    }
    this.onStopSubscribers.push(subscriber);
  }
}
