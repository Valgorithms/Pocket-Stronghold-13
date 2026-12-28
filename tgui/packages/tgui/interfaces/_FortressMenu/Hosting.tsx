import { Box, Button, NumberInput, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Line, Nothing, plural } from '../common/dwarf/parts';
import { HubData } from './types';

type Data = HubData & {
  recommended: number | null;
  line: { id: string; name: string; players: number }[];
  allow_private: boolean;
  world_now: {
    name: string;
    width: number;
    height: number;
    seed: number;
  } | null;
};

export const HostingPage = () => {
  const { act, data } = useBackend<Data>();
  const { hub, line, world_now } = data;
  return (
    <>
      <Section title="Slots">
        <Line
          icon="server"
          name="How many fortresses run at once"
          text={`${hub.running} running now. ${
            data.recommended === null
              ? 'The host has not said how many it can carry.'
              : `The host recommends ${data.recommended} at most.`
          } Lowering this stops none of them.`}
          buttons={
            <NumberInput
              width="5rem"
              minValue={0}
              maxValue={64}
              step={1}
              value={hub.most}
              onChange={(value) => act('limit', { value })}
            />
          }
        />
        <Line
          icon="lock"
          name="Private fortresses"
          text="A private fortress lets in only the players its leader approves."
          buttons={
            <>
              <Button
                selected={data.allow_private}
                onClick={() => act('private', { value: true })}
              >
                Allowed
              </Button>
              <Button
                selected={!data.allow_private}
                onClick={() => act('private', { value: false })}
              >
                Not allowed
              </Button>
            </>
          }
        />
      </Section>
      <Section title="Waiting for a slot">
        {line.length === 0 && <Nothing>No fortress is waiting.</Nothing>}
        {line.map((fortress, i) => (
          <Line
            key={fortress.id}
            icon="hourglass-half"
            name={`${i + 1}. ${fortress.name}`}
            text={`${plural(fortress.players, 'player')} waiting`}
          />
        ))}
      </Section>
      <Section
        title="The world"
        buttons={
          <Button icon="globe" onClick={() => act('designer')}>
            World Designer
          </Button>
        }
      >
        {world_now ? (
          <Box>
            {world_now.name}, {world_now.width} by {world_now.height} tiles,
            made from seed {world_now.seed}.
          </Box>
        ) : (
          <Nothing>The world is still being made.</Nothing>
        )}
      </Section>
    </>
  );
};
