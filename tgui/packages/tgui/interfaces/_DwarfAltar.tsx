import { Box, Button, Section } from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Good } from './common/dwarf/Goods';
import { amount, Tile, Tiles } from './common/dwarf/parts';

type Data = {
  favor: number;
  busy: BooleanLike;
  rituals: {
    path: string;
    name: string;
    desc: string;
    cost: number;
    picture?: string | null;
  }[];
  offerings: { name: string; favor: number; picture: string }[];
};

/** The altar of Armok: what the gods give, and what they take for it. */
export const _DwarfAltar = () => {
  const { act, data } = useBackend<Data>();
  const { favor = 0, busy, rituals = [], offerings = [] } = data;
  return (
    <Window theme="dwarf" width={620} height={560}>
      <Window.Content scrollable>
        <Tiles>
          <Tile value={amount(favor)} label="favor with Armok" />
        </Tiles>
        <Section title="Rituals">
          {rituals.map((rite) => (
            <Good
              key={rite.path}
              picture={rite.picture || undefined}
              name={rite.name}
              text={rite.desc}
              buttons={
                <Button
                  icon="hands"
                  disabled={favor < rite.cost || !!busy}
                  tooltip={
                    favor < rite.cost
                      ? `Needs ${amount(rite.cost - favor)} more favor`
                      : undefined
                  }
                  onClick={() => act('perform_rite', { path: rite.path })}
                >
                  {amount(rite.cost)} favor
                </Button>
              }
            />
          ))}
        </Section>
        <Section title="Offerings">
          <Box className="Depot__hint">
            Click the altar with one of these in your hand to give it to Armok.
          </Box>
          <Box className="Offerings">
            {offerings.map((gift) => (
              <Good
                key={gift.name}
                picture={gift.picture}
                name={gift.name}
                text={`${gift.favor} favor`}
              />
            ))}
          </Box>
        </Section>
      </Window.Content>
    </Window>
  );
};
