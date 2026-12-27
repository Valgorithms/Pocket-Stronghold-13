import { useState } from 'react';
import { Box, Button } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Catalogue, Thing } from './common/dwarf/Catalogue';
import { Forging } from './common/forging/Forging';
import { Heat } from './common/forging/Heat';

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
  /** What the ingot is being made into. The rest of the hammer work is ForgingData. */
  thing?: string;
};

/** SMITHING_RECIPE_ defines (code/__DEFINES/smithing_recipes.dm). */
const GROUPS = {
  tools: 'Tools',
  weapons: 'Weapons',
  armor: 'Armour',
  misc: 'Other',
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
      <Heat heat={data.heat} hottest={data.hottest} />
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

/** The anvil: first what to make of the ingot, then the hammer work. */
export const _Anvil = () => {
  const { data } = useBackend<Data>();
  const thing = (data.recipes || []).find(({ id }) => id === data.thing);
  return (
    <Window
      key={thing ? 'forging' : 'choosing'}
      theme="dwarf"
      width={thing ? 600 : 760}
      height={560}
    >
      <Window.Content>
        {thing ? <Forging thing={thing} /> : <Choosing />}
      </Window.Content>
    </Window>
  );
};
