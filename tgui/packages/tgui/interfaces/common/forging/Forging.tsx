import { useEffect, useRef, useState } from 'react';
import { Box, Button, KeyListener } from 'tgui-core/components';

import { useBackend } from '../../../backend';
import { Picture, Thing } from '../dwarf/Catalogue';
import { Meter, sentence } from '../dwarf/parts';
import { Heat } from './Heat';
import { placeAt, type Result, resultOf, type Work } from './rules';
import { HEIGHT, Scene, STROKE, type View, WIDTH } from './scene';

/** What the anvil says of the hammer work (forging.dm). */
export type ForgingData = Work & {
  metal: string;
  heat: number;
  hottest: number;
  /** Why the ingot can't be worked now. */
  why_not: string | null;
  /** The thing in the ingot's own metal. */
  picture?: string;
  /** The ingot fell apart under the last blow. */
  broken: boolean;
  shape: string;
  color: string | null;
  /** Worked into its shape once already. */
  shaped: boolean;
  work: number;
  needed: number;
  /** How many bad blows the metal can still take, of how many. */
  soundness: number;
  sound: number;
  quality: string;
  /** What another round makes of it, if it can get better. */
  better: string | null;
  can_better: boolean;
  /** The chance of a masterwork now, in percent. */
  masterwork: number;
  /** How many seconds the hammer takes from one end to the other. */
  pass_time: number;
  /** The last blow. */
  blow: { number: number; result: Result } | null;
};

/** The game takes a blow every 0.3 seconds. */
const REST = STROKE + 10;

const WORDS: Record<Result, string> = {
  true: 'True blow',
  good: 'Good blow',
  glance: 'Glanced off',
  miss: 'Cracked',
};

/** Whether the player's computer asks for less movement. */
const isCalm = () =>
  !!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;

/** Metal that fell apart had one crack too many, and the game says no more of it. */
const cracksOf = (data: ForgingData) =>
  data.broken ? data.sound : data.sound - data.soundness;

const viewOf = (data: ForgingData): View => {
  const done = data.work >= data.needed;
  return {
    shape: data.shape,
    part: data.work / data.needed,
    shaped: !!data.shaped,
    color: data.color || '',
    heat: Math.min(data.heat / data.hottest, 1),
    cracks: cracksOf(data),
    resting: !!data.why_not || done,
    done,
    broken: !!data.broken,
    spots: data.spots,
    width: data.width,
    true_part: data.true_part,
    glance_part: data.glance_part,
  };
};

type Said = { number: number; result: Result; x: number };

/** The metal on the anvil and the hammer over it. */
const Hammering = (props: {
  data: ForgingData;
  onBlow: (place: number) => void;
}) => {
  const { data, onBlow } = props;
  const view = viewOf(data);
  const still = view.resting || view.broken;
  const sheet = useRef<HTMLCanvasElement>(null);
  const scene = useRef<Scene>(undefined);
  /** How often the hammer went along the metal, and when it last came down. */
  const passes = useRef(0.5);
  const last = useRef(-REST);
  const count = useRef(0);
  const [said, setSaid] = useState<Said>();
  // The loop and the key listener outlive a render, so they look here for how things are.
  const now = useRef({ view, still, passTime: data.pass_time });
  now.current = { view, still, passTime: data.pass_time };

  useEffect(() => scene.current?.set(view));

  useEffect(() => {
    const ctx = sheet.current?.getContext('2d');
    if (!ctx) {
      return;
    }
    const shown = new Scene(now.current.view, isCalm());
    scene.current = shown;
    let frame = 0;
    let then = performance.now();
    const run = (time: number) => {
      const { still, passTime } = now.current;
      if (!still && time - last.current >= STROKE) {
        // A window that was hidden for a while goes on where it stopped.
        passes.current += Math.min(time - then, 100) / 1000 / passTime;
      }
      then = time;
      shown.draw(ctx, placeAt(passes.current), time);
      frame = requestAnimationFrame(run);
    };
    frame = requestAnimationFrame(run);
    return () => cancelAnimationFrame(frame);
  }, []);

  // The game has the last word on what a blow did.
  const { blow } = data;
  useEffect(() => {
    if (blow) {
      setSaid((was) => was && { ...was, result: blow.result });
    }
  }, [blow?.number]);

  const strike = useRef(() => {});
  strike.current = () => {
    const time = performance.now();
    if (now.current.still || time - last.current < REST) {
      return;
    }
    last.current = time;
    const place = placeAt(passes.current);
    const result = resultOf(place, now.current.view);
    scene.current?.strike(place, result, time);
    setSaid({
      number: ++count.current,
      result,
      x: ((scene.current?.x(place) ?? WIDTH / 2) / WIDTH) * 100,
    });
    onBlow(place);
  };

  return (
    <>
      <KeyListener
        onKeyDown={({ event }) => {
          if (event.code === 'Space') {
            event.preventDefault();
            if (!event.repeat) {
              strike.current();
            }
          }
        }}
      />
      <div className="Anvil" onPointerDown={() => strike.current()}>
        <canvas
          ref={sheet}
          className="Anvil__picture"
          width={WIDTH}
          height={HEIGHT}
        />
        {!!said && (
          <span
            key={said.number}
            className={`Anvil__said Anvil__said--${said.result}`}
            style={{ left: `${said.x}%` }}
          >
            {WORDS[said.result]}
          </span>
        )}
      </div>
      {!view.done && (
        <Button
          key="strike"
          fluid
          className="Button--big"
          icon="hammer"
          disabled={still}
          // On the way down, not when the mouse is let go. The keyboard comes through the listener above.
          onMouseDown={() => strike.current()}
        >
          Strike (Space)
        </Button>
      )}
    </>
  );
};

/** What the smith should know now. */
const adviceOf = (data: ForgingData) => {
  if (data.broken) {
    return 'The metal broke.';
  }
  if (data.work >= data.needed) {
    return null;
  }
  if (data.why_not) {
    return data.why_not;
  }
  if (data.soundness <= 1) {
    return 'One more crack breaks the metal.';
  }
  if (!data.blow) {
    return 'Strike when the hammer is over a thick spot. The middle of a spot counts double.';
  }
  if (data.heat < 200) {
    return 'The spots get narrower as the metal cools. You can heat it again.';
  }
  return 'A blow away from the spots cracks the metal.';
};

const Done = (props: { data: ForgingData; onGoOn: () => void }) => {
  const { data, onGoOn } = props;
  return (
    <>
      <Box className="Forging__ready">
        Ready. Take it with your tongs and cool it in water.
      </Box>
      {data.can_better ? (
        <>
          <Button
            key="go_on"
            fluid
            icon="hammer"
            disabled={!!data.why_not}
            onClick={onGoOn}
          >
            Go on for finer work
          </Button>
          <Box className="Catalogue__text">
            {data.why_not ||
              `Another round makes it ${data.better}. The hammer moves faster, and the piece can’t be cooled before the round is done.`}
          </Box>
        </>
      ) : (
        <Box className="Catalogue__text">It can’t be made any better.</Box>
      )}
    </>
  );
};

/** The hammer work, from the first blow to the finished piece. */
export const Forging = (props: { thing: Thing }) => {
  const { act, data } = useBackend<ForgingData>();
  const { thing } = props;
  const { work, needed, sound, masterwork } = data;
  const cracks = cracksOf(data);
  const done = work >= needed;
  return (
    <Box className="Forging">
      <Hammering data={data} onBlow={(place) => act('blow', { place })} />
      <Box className="Forging__under">
        <Box className="Forging__thing">
          <Picture
            className="Forging__picture"
            data={data.picture || thing.picture}
          />
          <Box>
            <Box className="Forging__name">{sentence(thing.name)}</Box>
            <Box className="Forging__quality">
              {sentence(data.quality)}, of {data.metal}
            </Box>
            {masterwork > 0 && (
              <Box className="Forging__quality">
                {masterwork}% chance of a masterwork
              </Box>
            )}
          </Box>
        </Box>
        <Box className="Forging__gauges">
          <Meter label="Work" value={work} goal={needed} />
          <Heat heat={data.heat} hottest={data.hottest} />
          <Box className="Cracks">
            <Box className="Meter__text">
              <span>Cracks</span>
              <span>
                {cracks} of {sound}
              </span>
            </Box>
            <Box className="Cracks__row">
              {Array.from({ length: sound }, (_, i) => (
                <span
                  key={i}
                  className={`Cracks__one${i < cracks ? ' Cracks__one--there' : ''}`}
                />
              ))}
            </Box>
          </Box>
        </Box>
        {done ? (
          <Done data={data} onGoOn={() => act('go_on')} />
        ) : (
          <Box className="Forging__advice">{adviceOf(data)}</Box>
        )}
      </Box>
    </Box>
  );
};
