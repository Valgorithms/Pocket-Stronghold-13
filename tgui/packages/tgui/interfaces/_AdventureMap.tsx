import { useState } from 'react';
import {
  Box,
  Button,
  NoticeBox,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import {
  Fortress,
  LayerButtons,
  Legends,
  Tile,
  WorldCanvas,
  WorldData,
} from './common/WorldCanvas';

type Quest = Tile & {
  text: string;
  done: BooleanLike;
  place: string;
};

type Panel = Tile & {
  description: string;
  about: string | null;
  days: number | null;
  refusal: string | null;
  told: string[];
};

type Data = WorldData & {
  travelling: BooleanLike;
  here: (Tile & { name: string }) | null;
  coin: number;
  fortresses: Fortress[];
  quests: Quest[];
  selected: Panel | null;
};

const PlacePanel = () => {
  const { act, data } = useBackend<Data>();
  const panel = data.selected;
  if (!panel) {
    return (
      <Section title="Place">
        <Box color="label">
          {data.travelling
            ? 'Click a tile to see how far it is.'
            : 'Pick the settlement your adventure begins in. Yellow dots are dwarves, white dots humans and green dots elves.'}
        </Box>
      </Section>
    );
  }
  const days = panel.days
    ? ` (${panel.days} day${panel.days === 1 ? '' : 's'})`
    : '';
  return (
    <Section
      title={`Place (${panel.x}, ${panel.y})`}
      buttons={
        <Button
          icon="hiking"
          color="good"
          disabled={!!panel.refusal}
          tooltip={panel.refusal}
          onClick={() => act('go')}
        >
          {data.travelling ? `Travel here${days}` : 'Begin here'}
        </Button>
      }
    >
      {!!panel.about && <NoticeBox info>{panel.about}</NoticeBox>}
      <Box mb={1}>{panel.description}</Box>
      {!!panel.refusal && <Box color="average">{panel.refusal}</Box>}
      {panel.told.length > 0 && (
        <>
          <Box mt={1} bold>
            What is told of this place
          </Box>
          {panel.told.map((line) => (
            <Box key={line}>{line}</Box>
          ))}
        </>
      )}
    </Section>
  );
};

export const _AdventureMap = () => {
  const { act, data } = useBackend<Data>();
  const [layer, setLayer] = useState('biome');
  const [tab, setTab] = useState('travel');
  const select = (x: number, y: number) => act('select', { x, y });
  const { here } = data;
  return (
    <Window theme="dwarf" width={980} height={700}>
      <Window.Content scrollable>
        <Stack>
          <Stack.Item>
            <Section title={data.name}>
              <LayerButtons layer={layer} onLayer={setLayer} />
              <WorldCanvas
                world={data}
                layer={layer}
                fortresses={data.fortresses}
                found={here ? [here] : []}
                selected={data.selected}
                onSelect={select}
              />
            </Section>
          </Stack.Item>
          <Stack.Item grow>
            <Tabs>
              <Tabs.Tab
                selected={tab === 'travel'}
                onClick={() => setTab('travel')}
              >
                {data.travelling ? 'Travel' : 'Begin'}
              </Tabs.Tab>
              <Tabs.Tab
                selected={tab === 'legends'}
                onClick={() => setTab('legends')}
              >
                Legends
              </Tabs.Tab>
            </Tabs>
            {tab === 'legends' ? (
              <Section title={`${data.years} years of history`}>
                <Legends
                  world={data}
                  onSelect={(x, y) => {
                    select(x, y);
                    setTab('travel');
                  }}
                />
              </Section>
            ) : (
              <>
                {here && (
                  <Section title="The party">
                    <Box>
                      On the road from {here.name}, with {data.coin} coins.
                    </Box>
                    <Button
                      mt={1}
                      icon="map-marker"
                      onClick={() => select(here.x, here.y)}
                    >
                      Show where we are
                    </Button>
                  </Section>
                )}
                {data.quests.length > 0 && (
                  <Section title="Quests">
                    {data.quests.map((quest) => (
                      <Stack key={quest.text} mb={1}>
                        <Stack.Item grow>
                          {quest.text}
                          {!!quest.done && (
                            <Box color="good">
                              Done. The reward waits in {quest.place}.
                            </Box>
                          )}
                        </Stack.Item>
                        <Stack.Item>
                          <Button
                            icon="map-marker"
                            tooltip={`Show ${quest.place}`}
                            onClick={() => select(quest.x, quest.y)}
                          />
                        </Stack.Item>
                      </Stack>
                    ))}
                  </Section>
                )}
                <PlacePanel />
              </>
            )}
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
