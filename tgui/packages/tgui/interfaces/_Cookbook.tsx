import { useState } from 'react';
import { Box } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Catalogue, Need, Needs, Thing } from './common/dwarf/Catalogue';
import { plural } from './common/dwarf/parts';

type Dish = Thing & { needs: Need[] };

type Data = {
  dishes: Dish[];
  /** How many more there are than this dwarf knows. */
  unknown: number;
};

/** The dishes a dwarf knows. */
export const _Cookbook = () => {
  const { data } = useBackend<Data>();
  const { dishes = [], unknown } = data;
  const [looked, setLooked] = useState<string | null>(null);
  const chosen = dishes.find((dish) => dish.id === looked);
  return (
    <Window theme="dwarf" width={760} height={560}>
      <Window.Content>
        <Catalogue
          things={dishes}
          chosen={chosen}
          onChoose={setLooked}
          empty={
            (dishes.length
              ? 'Pick a dish to see how it is made. '
              : 'You don’t know any dishes yet. ') +
            (unknown
              ? `You learn ${plural(unknown, 'more dish', 'more dishes')} by cooking.`
              : '')
          }
        >
          <Needs needs={chosen?.needs || []} />
          {!!unknown && (
            <Box className="Catalogue__text">
              You learn {plural(unknown, 'more dish', 'more dishes')} by
              cooking.
            </Box>
          )}
        </Catalogue>
      </Window.Content>
    </Window>
  );
};
