import { Box, Button } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Catalogue, Need, Needs, Thing } from './common/dwarf/Catalogue';

type Recipe = Thing & { makes: number; needs: Need[] };

type Data = {
  recipes: Recipe[];
  chosen: string | null;
  /** How much of each needed thing lies on the table. */
  have: Record<string, number>;
  begun: boolean;
  ready: boolean;
  busy: boolean;
};

/** A workbench, a carpenter's table or a tailor's table. */
export const _Workshop = () => {
  const { act, data } = useBackend<Data>();
  const { recipes = [], have = {}, begun, ready, busy } = data;
  const chosen = recipes.find((recipe) => recipe.id === data.chosen);
  return (
    <Window theme="dwarf" width={760} height={560}>
      <Window.Content>
        <Catalogue
          things={recipes}
          chosen={chosen}
          onChoose={(id) => act('choose', { id })}
          locked={
            busy
              ? 'Somebody is working here'
              : begun
                ? 'Take back what lies on the table first'
                : null
          }
          empty="Pick what you want to make."
        >
          <Needs needs={chosen?.needs || []} have={have} />
          {!!chosen && chosen.makes > 1 && (
            <Box className="Catalogue__text">Makes {chosen.makes} at once.</Box>
          )}
          <Box className="Catalogue__text">
            {busy
              ? 'Somebody is working here.'
              : ready
                ? 'Everything is there.'
                : 'Click the table with each of these in your hand.'}
          </Box>
          <Box className="Catalogue__buttons">
            {!!ready && (
              <Button
                fluid
                className="Button--big"
                icon="hammer"
                disabled={busy}
                onClick={() => act('assemble')}
              >
                Put it together
              </Button>
            )}
            {!!begun && (
              <Button
                fluid
                icon="undo"
                disabled={busy}
                onClick={() => act('take_back')}
              >
                Take everything back
              </Button>
            )}
          </Box>
        </Catalogue>
      </Window.Content>
    </Window>
  );
};
