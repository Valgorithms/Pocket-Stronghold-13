import { useEffect, useRef, useState } from 'react';
import { Box, Button, Icon, KeyListener } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Catalogue, Picture, Thing } from './common/dwarf/Catalogue';
import { Meter, plural, sentence } from './common/dwarf/parts';

type Recipe = Thing & { makes: string };

type Data = {
  recipes: Recipe[];
  metal: string;
  heat: number;
  hottest: number;
  /** Why the ingot can't be worked now. */
  why_not: string | null;
  /** What the metal can become, until something is chosen. */
  fitting?: string[];
  /** What the ingot is being made into, and how far that is. */
  thing?: string;
  /** The thing in the ingot's own metal. */
  picture?: string;
  blows: number;
  needed: number;
  grade: number;
  misses_left: number;
  /** How far the mark runs in a second, and how wide a field is, on a bar of 300. */
  speed: number;
  field: number;
};

/** SMITHING_RECIPE_ defines (code/__DEFINES/smithing_recipes.dm). */
const GROUPS = {
  tools: 'Tools',
  weapons: 'Weapons',
  armor: 'Armour',
  misc: 'Other',
};

const BAR = 300;

/** The server takes a blow every 0.3 seconds. */
const REST = 350;

/** Where the mark is after so many seconds, running to and fro along the bar. */
export const markAt = (seconds: number, speed: number) =>
  BAR - Math.abs(((seconds * speed) % (2 * BAR)) - BAR);

/** Where the two fields begin. */
export const fieldsOf = (field: number) => [50, 250 - field];

export const landsWell = (mark: number, field: number) =>
  fieldsOf(field).some((from) => mark > from && mark < from + field);

const part = (x: number) => `${(x / BAR) * 100}%`;

/** The bar with the running mark, and the hammer. */
const Hammering = (props: {
  speed: number;
  field: number;
  resting: boolean;
  onBlow: (well: boolean) => void;
}) => {
  const { speed, field, resting, onBlow } = props;
  const mark = useRef<HTMLDivElement>(null);
  const place = useRef(0);
  const last = useRef(0);
  const [struck, setStruck] = useState<{ at: number; well: boolean }>();
  useEffect(() => {
    if (resting) {
      return;
    }
    let frame = 0;
    // From where it is now, so that it doesn't jump when the speed changes.
    let start = performance.now() - (place.current / speed) * 1000;
    const run = (now: number) => {
      place.current = markAt((now - start) / 1000, speed);
      if (mark.current) {
        mark.current.style.left = part(place.current);
      }
      frame = requestAnimationFrame(run);
    };
    frame = requestAnimationFrame(run);
    return () => cancelAnimationFrame(frame);
  }, [speed, resting]);
  const strike = () => {
    const now = performance.now();
    if (resting || now - last.current < REST) {
      return;
    }
    last.current = now;
    const well = landsWell(place.current, field);
    setStruck({ at: place.current, well });
    onBlow(well);
  };
  return (
    <>
      <KeyListener
        onKeyDown={({ event }) => {
          if (event.code === 'Space') {
            event.preventDefault();
            if (!event.repeat) {
              strike();
            }
          }
        }}
      />
      <Box className="Strike">
        {fieldsOf(field).map((from) => (
          <div
            key={from}
            className="Strike__field"
            style={{ left: part(from), width: part(field) }}
          />
        ))}
        {!!struck && (
          <div
            className={`Strike__last${struck.well ? ' Strike__last--well' : ''}`}
            style={{ left: part(struck.at) }}
          />
        )}
        <div ref={mark} className="Strike__mark" />
      </Box>
      <Box className="Strike__said">
        {struck ? (
          <>
            <Icon
              name={struck.well ? 'check' : 'times'}
              color={struck.well ? 'good' : 'bad'}
              mr={1}
            />
            {struck.well ? 'Well struck.' : 'A bad blow.'}
          </>
        ) : (
          'Strike while the mark is over a bright field.'
        )}
      </Box>
      <Button
        fluid
        className="Button--big"
        icon="hammer"
        disabled={resting}
        onClick={strike}
      >
        Strike (Space)
      </Button>
    </>
  );
};

const Heat = () => {
  const { data } = useBackend<Data>();
  const { heat, hottest } = data;
  return (
    <Box className="Heat">
      <Box className="Heat__text">
        <span>Heat</span>
        <span>
          {heat <= 0
            ? 'Cold'
            : heat < 100
              ? 'Cooling, be quick'
              : heat < 200
                ? 'Very hot'
                : 'Red-hot'}
        </span>
      </Box>
      <Box className="Heat__bar">
        <Box
          className="Heat__fill"
          style={{ width: `${Math.min(heat / hottest, 1) * 100}%` }}
        />
      </Box>
    </Box>
  );
};

const Choosing = () => {
  const { act, data } = useBackend<Data>();
  const { recipes = [], fitting = [], metal, why_not } = data;
  const [looked, setLooked] = useState<string | null>(null);
  const things = recipes.filter(({ id }) => fitting.includes(id));
  const chosen = things.find(({ id }) => id === looked);
  if (!things.length) {
    return (
      <Box className="Catalogue__text">Nothing can be made of {metal}.</Box>
    );
  }
  return (
    <Catalogue
      things={things}
      chosen={chosen}
      onChoose={setLooked}
      groups={GROUPS}
      empty={`Pick what to make of the ${metal} ingot.`}
    >
      {!!chosen && chosen.makes !== '1' && (
        <Box className="Catalogue__text">One ingot gives {chosen.makes}.</Box>
      )}
      <Heat />
      <Box className="Catalogue__buttons">
        <Button
          fluid
          className="Button--big"
          icon="hammer"
          disabled={!!why_not}
          onClick={() => act('choose', { id: chosen?.id })}
        >
          Forge this
        </Button>
      </Box>
      <Box className="Catalogue__text">
        {why_not || 'You can’t change your mind after the first blow.'}
      </Box>
    </Catalogue>
  );
};

const Forging = (props: { thing: Recipe }) => {
  const { act, data } = useBackend<Data>();
  const { thing } = props;
  const { blows, needed, grade, misses_left, why_not, metal, picture } = data;
  const done = blows >= needed;
  return (
    <Box className="Forging">
      <Box className="Forging__thing">
        <Picture
          className="Catalogue__picture"
          data={picture || thing.picture}
        />
        <Box className="Catalogue__name">{sentence(thing.name)}</Box>
        <Box className="Catalogue__text">
          Of {metal}
          {grade > 1 ? `, worked over ${plural(grade - 1, 'time')} more` : ''}
        </Box>
      </Box>
      <Box className="Forging__work">
        <Meter label="Good blows" value={blows} goal={needed} />
        <Heat />
        {done ? (
          <>
            <Box className="Strike__said">
              <Icon name="check" color="good" mr={1} />
              Ready. Take it with your tongs and cool it in water.
            </Box>
            <Button
              fluid
              icon="hammer"
              disabled={!!why_not}
              onClick={() => act('go_on')}
            >
              Go on for finer work
            </Button>
            <Box className="Catalogue__text">
              The mark runs faster then, and it takes a few more blows.
            </Box>
          </>
        ) : (
          <>
            <Hammering
              speed={data.speed}
              field={data.field}
              resting={!!why_not}
              onBlow={(well) => act('blow', { well })}
            />
            <Box className="Catalogue__text">
              {why_not ||
                (misses_left <= 1
                  ? 'One more bad blow breaks the ingot.'
                  : `The ingot breaks after ${misses_left} more bad blows.`)}
            </Box>
          </>
        )}
      </Box>
    </Box>
  );
};

/** The anvil: first what to make of the ingot, then the hammer work. */
export const _Anvil = () => {
  const { data } = useBackend<Data>();
  const thing = (data.recipes || []).find(({ id }) => id === data.thing);
  return (
    <Window
      key={thing ? 'forging' : 'choosing'}
      theme="dwarf"
      width={thing ? 560 : 760}
      height={thing ? 380 : 560}
    >
      <Window.Content>
        {thing ? <Forging thing={thing} /> : <Choosing />}
      </Window.Content>
    </Window>
  );
};
