import { useState } from 'react';
import { Box, Button } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Catalogue, Thing } from './common/dwarf/Catalogue';

type Recipe = Thing & {
  /** How much of the stack one goes for, and how many it gives. */
  takes: number;
  makes: number;
  /** How many times over it can be made in one go. */
  at_once: number;
  tools: string[];
};

type Data = {
  recipes: Recipe[];
  amount: number;
  of: string;
};

/** How many times over to offer: once, a few, and as many as there is stuff for. */
export const howMany = (most: number) =>
  [1, 5, 10, most].filter(
    (n, i, all) => n > 0 && n <= most && all.indexOf(n) === i,
  );

/** What can be made of a stack in the hand, such as candles of tallow. */
export const _Stack = () => {
  const { act, data } = useBackend<Data>();
  const { recipes = [], amount, of } = data;
  const [looked, setLooked] = useState<string | null>(null);
  const chosen =
    recipes.length === 1
      ? recipes[0]
      : recipes.find((recipe) => recipe.id === looked);
  const most = chosen
    ? Math.min(Math.floor(amount / chosen.takes), chosen.at_once)
    : 0;
  return (
    <Window theme="dwarf" width={600} height={420}>
      <Window.Content>
        <Catalogue
          things={recipes}
          chosen={chosen}
          onChoose={setLooked}
          empty="Pick what you want to make."
        >
          <Box className="Catalogue__text">
            Takes {chosen?.takes} of your {amount} {of}.
          </Box>
          {!!chosen?.tools.length && (
            <Box className="Catalogue__text">
              You need {chosen.tools.join(' and ')} at hand.
            </Box>
          )}
          <Box className="Catalogue__buttons">
            {howMany(most).map((times) => (
              <Button
                key={times}
                fluid
                className="Button--big"
                icon="hammer"
                onClick={() => act('make', { id: chosen?.id, times })}
              >
                Make {times * (chosen?.makes || 1)}
              </Button>
            ))}
            {!most && (
              <Box className="Catalogue__text">You don&apos;t have enough.</Box>
            )}
          </Box>
        </Catalogue>
      </Window.Content>
    </Window>
  );
};
