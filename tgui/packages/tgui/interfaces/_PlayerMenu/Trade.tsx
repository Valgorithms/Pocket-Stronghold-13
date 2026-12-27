import { Box, Button, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Nothing, plural } from '../common/dwarf/parts';
import { Portrait } from './Portrait';

type Trade = { name: string; kit: string };

type Data = {
  trades: Trade[];
  fighters: Trade[];
  skills: { id: string; name: string; text: string }[];
  levels: string[];
  trade: string | null;
  may_fight: boolean;
  known: Record<string, number>;
  points: number;
  highest: number;
};

const Trades = (props: { trades: Trade[]; locked?: boolean }) => {
  const { act, data } = useBackend<Data>();
  return (
    <Box className="Trades">
      {props.trades.map(({ name, kit }) => (
        <button
          key={name}
          type="button"
          className={`Pick${name === data.trade ? ' Pick--chosen' : ''}`}
          disabled={props.locked}
          onClick={() => act('trade', { name })}
        >
          <span className="Pick__name">{name}</span>
          <span className="Pick__text">{kit}</span>
        </button>
      ))}
    </Box>
  );
};

const Skills = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Section
      title="Skills"
      buttons={
        <Box inline color={data.points ? 'good' : 'label'}>
          {plural(data.points, 'point')} left
        </Box>
      }
    >
      <Box className="Skills">
        {data.skills.map(({ id, name, text }) => {
          const level = data.known[id] || 0;
          return (
            <Box
              key={id}
              className={`Skills__row${level ? ' Skills__row--known' : ''}`}
            >
              <Box className="Skills__name">
                <span title={text}>{name}</span>
              </Box>
              <Box className="Skills__level">{data.levels[level]}</Box>
              <Button
                icon="minus"
                disabled={!level}
                onClick={() => act('skill', { id, more: false })}
              />
              <Button
                icon="plus"
                disabled={!data.points || level >= data.highest}
                tooltip={level >= data.highest ? 'As good as it starts' : text}
                onClick={() => act('skill', { id, more: true })}
              />
            </Box>
          );
        })}
      </Box>
    </Section>
  );
};

export const TradePage = () => {
  const { data } = useBackend<Data>();
  return (
    <Box className="Looks">
      <Box className="Looks__side">
        <Portrait />
      </Box>
      <Box className="Looks__main">
        <Section title="Trade">
          <Trades trades={data.trades} />
        </Section>
        <Section title="Fighters">
          <Trades trades={data.fighters} locked={!data.may_fight} />
          {!data.may_fight && (
            <Nothing>
              You can start as a fighter after 10 hours of play.
            </Nothing>
          )}
        </Section>
        <Skills />
      </Box>
    </Box>
  );
};
