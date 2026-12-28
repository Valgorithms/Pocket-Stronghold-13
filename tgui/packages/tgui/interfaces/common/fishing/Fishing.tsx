import { useEffect, useRef, useState } from 'react';
import { Box, Button, KeyListener } from 'tgui-core/components';

import { useBackend } from '../../../backend';
import {
  type FishInfo,
  type Happening,
  HEIGHT,
  type Phase,
  Pond,
  WIDTH,
} from './pond';
import { Scene } from './scene';

/** What the game says of the water (fishing_rod.dm). */
export type FishingData = {
  cave: boolean;
  fish: FishInfo[];
  /** How many fish are left here until the season changes. */
  left: number;
  sunken: boolean;
  line_out: boolean;
  hooked: string | null;
  waiting: boolean;
  /** From 0 to 1. */
  skill: number;
  news: { number: number; text: string; picture: string | null } | null;
  /** The biggest fish anybody caught. */
  biggest: string | null;
};

const ADVICE: Record<Phase, string> = {
  ready: 'Hold to draw the rod back, and let go to cast.',
  draws: 'Let go to cast.',
  flies: 'Let go to cast.',
  sinks: 'Tap to make the hook twitch. Strike when a fish bites.',
  fights: 'Hold to reel in. Let go while the fish runs, or the line snaps.',
};

const said = (happening: Happening): string | null => {
  switch (happening.what) {
    case 'cast':
      return '';
    case 'bite':
      return 'A bite! Strike now.';
    case 'hook':
      return `You hooked ${happening.fish.name === 'olm' ? 'an' : 'a'} ${happening.fish.name}.`;
    case 'missed':
      return `Too late. The ${happening.fish.name} let go.`;
    case 'snapped':
      return `The line snapped, and the ${happening.fish.name} is gone.`;
    case 'slipped':
      return `The line hung loose, and the ${happening.fish.name} slipped off the hook.`;
    case 'scared':
      return `You scared the ${happening.fish.name}.`;
    default:
      return null;
  }
};

/** The pond, with the button that does everything. */
const Water = (props: { data: FishingData; onSay: (text: string) => void }) => {
  const { act } = useBackend<FishingData>();
  const { data, onSay } = props;
  const sheet = useRef<HTMLCanvasElement>(null);
  const pond = useRef<Pond>(undefined);
  const [phase, setPhase] = useState<Phase>('ready');
  // The loop outlives a render, so it looks here for how things are.
  const now = useRef({ data, onSay, act });
  now.current = { data, onSay, act };

  if (!pond.current) {
    pond.current = new Pond(data.skill);
  }
  useEffect(() => {
    if (pond.current) {
      pond.current.skill = data.skill;
      pond.current.stock(data.fish || [], !!data.sunken);
    }
  });

  useEffect(() => {
    const water = pond.current;
    const ctx = sheet.current?.getContext('2d');
    if (!ctx || !water) {
      return;
    }
    const scene = new Scene(!!now.current.data.cave);
    let frame = 0;
    let then = performance.now();
    const run = (time: number) => {
      water.step((time - then) / 1000);
      then = time;
      scene.draw(ctx, water);
      setPhase(water.phase);
      for (const happening of water.news()) {
        const { act, onSay } = now.current;
        const text = said(happening);
        if (text !== null) {
          onSay(text);
        }
        switch (happening.what) {
          case 'cast':
          case 'land':
          case 'sunken':
          case 'line_in':
            act(happening.what);
            break;
          case 'hook':
            act('hook', { id: happening.fish.id });
            break;
          case 'snapped':
          case 'slipped':
            act('line_in');
            break;
          default:
        }
      }
      frame = requestAnimationFrame(run);
    };
    frame = requestAnimationFrame(run);
    return () => cancelAnimationFrame(frame);
  }, []);

  // Letting go counts wherever the mouse is by then.
  useEffect(() => {
    const letGo = () => pond.current?.release();
    window.addEventListener('pointerup', letGo);
    window.addEventListener('blur', letGo);
    return () => {
      window.removeEventListener('pointerup', letGo);
      window.removeEventListener('blur', letGo);
    };
  }, []);

  const press = () => {
    if (!now.current.data.waiting && now.current.data.fish.length) {
      pond.current?.press();
    }
  };

  return (
    <>
      <KeyListener
        onKeyDown={({ event }) => {
          if (event.code === 'Space') {
            event.preventDefault();
            if (!event.repeat) {
              press();
            }
          }
        }}
        onKeyUp={({ event }) => {
          if (event.code === 'Space') {
            event.preventDefault();
            pond.current?.release();
          }
        }}
      />
      <div className="Angling__water" onPointerDown={press}>
        <canvas
          ref={sheet}
          className="Angling__picture"
          width={WIDTH}
          height={HEIGHT}
        />
      </div>
      <Box className="Angling__advice">
        {data.waiting
          ? 'You sit and wait for a bite.'
          : data.fish.length
            ? `${ADVICE[phase]} (Space or mouse)`
            : 'No fish are left here. More come with the next season.'}
      </Box>
    </>
  );
};

/** The window of somebody who fishes. */
export const Fishing = () => {
  const { act, data } = useBackend<FishingData>();
  const { left = 0, waiting, news, biggest, fish = [] } = data;
  const [text, setText] = useState('');
  // What the game says of a catch comes last.
  useEffect(() => {
    if (news) {
      setText(news.text);
    }
  }, [news?.number]);
  return (
    <Box className="Angling">
      <Water data={{ ...data, fish }} onSay={setText} />
      <Box className="Angling__said">{text || '\u00a0'}</Box>
      <Box className="Angling__under">
        <Button
          icon="hourglass-half"
          disabled={!!waiting || !fish.length}
          tooltip="Leave the rod alone and wait for a bite. It is slower, and strong fish mostly get away."
          onClick={() => act('wait')}
        >
          Sit and wait
        </Button>
        <Box className="Angling__facts">
          <Box>
            {left
              ? `${left} fish left here this season`
              : 'Fished out until next season'}
          </Box>
          {!!biggest && <Box>Biggest catch: {biggest}</Box>}
        </Box>
      </Box>
    </Box>
  );
};
