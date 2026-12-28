import { NoticeBox, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import {
  amount,
  Line,
  Nothing,
  plural,
  Tile,
  Tiles,
} from '../common/dwarf/parts';

type Home = {
  name: string;
  population: number;
  settlements: number | null;
  nearest: string | null;
  distance: number | null;
  at_war: boolean;
  rank: string | null;
  reported: number;
  caravan: string;
  wave_minutes: number | null;
  wave_wealth: number;
};

export const HomePage = () => {
  const { data } = useBackend<{ home: Home | null }>();
  const { home } = data;
  if (!home) {
    return (
      <Section>
        <Nothing>This fortress belongs to no civilization.</Nothing>
      </Section>
    );
  }
  return (
    <>
      {!!home.at_war && (
        <NoticeBox danger>
          {home.name} is at war, so fewer migrants set out.
        </NoticeBox>
      )}
      <Tiles>
        <Tile value={amount(home.population)} label="people at home" />
        {home.settlements !== null && (
          <Tile value={amount(home.settlements)} label="settlements" />
        )}
        <Tile value={amount(home.reported)} label="wealth reported to them" />
      </Tiles>
      <Section title={home.name}>
        <Line
          icon="crown"
          name="Standing"
          text={
            home.rank
              ? `The fortress is a ${home.rank}.`
              : 'The fortress is an outpost. The liaison raises it once it is a town.'
          }
        />
        {!!home.nearest && (
          <Line
            icon="map-marker-alt"
            name={`Nearest settlement: ${home.nearest}`}
            text={
              home.distance === null
                ? undefined
                : `${plural(home.distance, 'region')} away`
            }
          />
        )}
        <Line
          icon="users"
          name="Migrants"
          text={
            home.wave_minutes !== null
              ? `The next ones set out in about ${plural(home.wave_minutes, 'minute')} of play.`
              : `More come once the liaison has reported ${amount(home.wave_wealth)} wealth.`
          }
        />
        <Line icon="handshake" name="Trade" text={home.caravan} />
      </Section>
    </>
  );
};
