import { useState } from 'react';
import { Box, Button } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Catalogue, Need, Needs, Thing } from './common/dwarf/Catalogue';

type Blueprint = Thing & { wide: number; high: number; needs: Need[] };

type Data = {
  blueprints: Blueprint[];
  /** What the hammer marks out now. */
  chosen: string | null;
};

/** BLUEPRINT_CAT_ defines (code/__DEFINES/blueprints.dm). */
const GROUPS = {
  construction: 'Walls and doors',
  craftsmanship: 'Workshops',
  'food processing': 'Kitchen',
  decoration: 'Furniture',
  utils: 'Useful things',
  misc: 'Other',
};

export const _BuilderHammer = () => {
  const { act, data } = useBackend<Data>();
  const { blueprints = [] } = data;
  const [looked, setLooked] = useState<string | null>(null);
  const chosen = blueprints.find(({ id }) => id === (looked || data.chosen));
  return (
    <Window theme="dwarf" width={760} height={600}>
      <Window.Content>
        <Catalogue
          things={blueprints}
          chosen={chosen}
          onChoose={setLooked}
          groups={GROUPS}
          empty="Pick what you want to build."
        >
          <Needs needs={chosen?.needs || []} />
          {!!chosen && chosen.wide * chosen.high > 1 && (
            <Box className="Catalogue__text">
              Stands on {chosen.wide} by {chosen.high} tiles.
            </Box>
          )}
          <Box className="Catalogue__buttons">
            <Button
              fluid
              className="Button--big"
              icon="hammer"
              onClick={() => act('select_blueprint', { path: chosen?.id })}
            >
              Build this
            </Button>
          </Box>
          <Box className="Catalogue__text">
            Then click the ground with the hammer, bring what it takes, and
            hammer it together.
          </Box>
        </Catalogue>
      </Window.Content>
    </Window>
  );
};
