import { type FishInfo, type Happening, Pond } from './pond';

const fish = (more: Partial<FishInfo> = {}): FishInfo => ({
  id: '1',
  kind: 'perch',
  name: 'perch',
  kilos: 1,
  size: 0.35,
  depth: 0.35,
  strength: 0.3,
  wary: 0.15,
  fight: 1.8,
  ...more,
});

/** The same chances every time. */
const dice = (seed: number) => () => {
  seed = (seed * 16807) % 2147483647;
  return seed / 2147483647;
};

const cast = (pond: Pond, back = 0.7) => {
  pond.press();
  pond.step(back / 3);
  pond.step(back / 3);
  pond.step(back / 3);
  pond.release();
};

/** Somebody who twitches the hook, strikes in time and gives line when the fish runs. */
const play = (pond: Pond, seconds: number, careful = true) => {
  const news: { at: number; one: Happening }[] = [];
  let sinking = 0;
  for (let i = 0; i < seconds * 20; i++) {
    const biting = pond.fish.some((one) => one.mood === 'bites');
    if (pond.phase === 'ready') {
      cast(pond, 0.45 + (i % 5) * 0.1);
      sinking = 0;
    } else if (pond.phase === 'sinks') {
      sinking += 0.05;
      if (sinking > 9 && !biting) {
        // Nothing here: in with it, and cast again.
        pond.press();
      } else if (pond.held) {
        pond.release();
      } else if (biting || i % 16 === 0) {
        pond.press();
      }
    } else if (pond.phase === 'fights') {
      if (careful && (pond.running || pond.strain > 0.7)) {
        pond.release();
      } else {
        pond.press();
      }
    }
    pond.step(0.05);
    news.push(...pond.news().map((one) => ({ at: pond.time, one })));
    if (news.some(({ one }) => one.what === 'land')) {
      break;
    }
  }
  return news;
};

describe('the fishing pond', () => {
  it('casts farther the farther the rod is drawn back', () => {
    const reach = [0.2, 0.85].map((back) => {
      const pond = new Pond(0);
      cast(pond, back);
      while (pond.phase === 'flies') {
        pond.step(0.05);
      }
      return pond.hook.x;
    });
    expect(reach[1]).toBeLessThan(reach[0] - 40);
    expect(reach[1]).toBeGreaterThan(10);
  });

  it.each([
    ['a perch', fish()],
    ['a trout', fish({ depth: 0.5, strength: 0.55, wary: 0.5, fight: 2.3 })],
    [
      'a great catfish',
      fish({ size: 1, depth: 0.92, strength: 0.95, wary: 0.3, fight: 3.1 }),
    ],
  ])('lets a careful beginner land %s, never too soon', (_, info) => {
    let landed = 0;
    for (let seed = 1; seed <= 8; seed++) {
      const pond = new Pond(0, dice(seed));
      pond.stock([info], false);
      const news = play(pond, 180);
      const land = news.find(({ one }) => one.what === 'land');
      if (!land) {
        continue;
      }
      landed++;
      const hook = news.filter(({ one }) => one.what === 'hook').pop();
      expect(land.at - (hook?.at || 0)).toBeGreaterThan(info.fight + 0.3);
    }
    expect(landed).toBeGreaterThanOrEqual(6);
  });

  it('keeps the fish apart, also when they look at the hook', () => {
    let crowded = 0;
    let looked = 0;
    let checks = 0;
    for (let seed = 1; seed <= 6; seed++) {
      const pond = new Pond(0.3, dice(seed));
      pond.stock(
        [
          fish(),
          fish({ id: '2', depth: 0.5, size: 0.5, wary: 0.5 }),
          fish({ id: '3', depth: 0.92, size: 0.93 }),
          fish({ id: '4', size: 0.4 }),
          fish({ id: '5', size: 0.3 }),
        ],
        false,
      );
      for (let i = 0; i < 1200; i++) {
        if (pond.phase === 'ready') {
          cast(pond);
        } else if (pond.phase === 'sinks' && i % 16 === 0) {
          pond.press();
        } else {
          pond.release();
        }
        pond.step(0.05);
        const looking = pond.fish.filter(({ mood }) => mood === 'looks');
        looked = Math.max(looked, looking.length);
        for (const one of pond.fish) {
          checks++;
          crowded += pond.fish.some(
            (other) =>
              other !== one &&
              Math.abs(other.x - one.x) < 18 &&
              Math.abs(other.y - one.y) < 7,
          )
            ? 1
            : 0;
        }
      }
    }
    expect(looked).toBeLessThanOrEqual(2);
    expect(crowded / checks).toBeLessThan(0.05);
  });

  it('snaps the line of somebody who only reels', () => {
    const pond = new Pond(0, dice(3));
    pond.stock([fish({ strength: 0.85, fight: 2.9 })], false);
    const what = play(pond, 120, false).map(({ one }) => one.what);
    expect(what).toContain('snapped');
    expect(what).not.toContain('land');
  });

  it('gives a skilled fisher more time and a stronger hand', () => {
    expect(new Pond(1).biteTime).toBeGreaterThan(new Pond(0).biteTime);
  });

  it('raises what lies on the bed', () => {
    const pond = new Pond(0, dice(5));
    pond.stock([], true);
    if (pond.sunken) {
      pond.sunken.x = 100;
    }
    const seen: string[] = [];
    for (let back = 0.3; back < 0.9 && !pond.raising; back += 0.04) {
      cast(pond, back);
      for (let i = 0; i < 400 && !pond.raising; i++) {
        // On the bed it is drawn along by short pulls.
        if (i > 180 && i % 8 === 0) {
          pond.press();
        } else {
          pond.release();
        }
        pond.step(0.05);
        if (pond.phase === 'ready') {
          break;
        }
      }
    }
    expect(pond.raising).toBe(true);
    pond.release();
    pond.press();
    for (let i = 0; i < 400; i++) {
      pond.step(0.05);
      seen.push(...pond.news().map(({ what }) => what));
    }
    expect(seen).toContain('sunken');
    // The game has not heard of it yet: it does not lie there again.
    pond.time -= 19;
    pond.stock([], true);
    expect(pond.sunken).toBeNull();
  });

  it('does not bring back a fish that was just landed', () => {
    const pond = new Pond(0.5, dice(2));
    pond.stock([fish()], false);
    play(pond, 180);
    pond.stock([fish()], false);
    expect(pond.fish).toHaveLength(0);
  });
});
