import { useState } from 'react';
import {
  Box,
  Button,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
  Table,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import {
  Fortress,
  LayerButtons,
  Legends,
  WorldCanvas,
  WorldData,
} from './common/WorldCanvas';

type Neighbour = {
  name: string;
  type: string;
  distance: number;
  civ: string | null;
  hostile: boolean;
};

type Panel = {
  x: number;
  y: number;
  biome: string;
  description: string;
  elevation: number;
  rainfall: number;
  temperature: number;
  drainage: number;
  trees: number;
  savagery: number;
  evil: number;
  river: string;
  refusal: string | null;
  site?: string;
  fortress?: string;
  neighbours: Neighbour[];
  home: string | null;
  told: string[];
};

type Data = WorldData & {
  fortresses: Fortress[];
  found: { x: number; y: number }[];
  wants: string[];
  can_embark: boolean;
  stale: boolean;
  selected: Panel | null;
};

const WANTS = [
  ['river', 'A river'],
  ['wooded', 'Woods'],
  ['mountain', 'Mountains'],
  ['calm', 'Calm'],
  ['warm', 'Warm'],
  ['far_from_enemies', 'Far from enemies'],
];

const SitePanel = () => {
  const { act, data } = useBackend<Data>();
  const panel = data.selected;
  if (!panel) {
    return (
      <Section title="Site">
        <Box color="label">
          Click a tile to see it, or use Find Site. White squares are
          fortresses, coloured dots are the sites of other peoples and red
          squares are volcanoes.
        </Box>
      </Section>
    );
  }
  return (
    <Section
      title={`Site (${panel.x}, ${panel.y})`}
      buttons={
        data.can_embark && (
          <Button
            icon="flag"
            disabled={!!panel.refusal || data.stale}
            tooltip={panel.refusal || 'Name the fortress and embark here'}
            onClick={() => act('embark')}
          >
            Embark here
          </Button>
        )
      }
    >
      <Box mb={1}>{panel.description}</Box>
      {!!panel.site && <NoticeBox info>{panel.site}</NoticeBox>}
      {!!panel.fortress && <NoticeBox>{panel.fortress}</NoticeBox>}
      <LabeledList>
        <LabeledList.Item label="River">{panel.river}</LabeledList.Item>
        <LabeledList.Item label="Trees">{panel.trees}</LabeledList.Item>
        <LabeledList.Item label="Elevation">{panel.elevation}</LabeledList.Item>
        <LabeledList.Item label="Rainfall">{panel.rainfall}</LabeledList.Item>
        <LabeledList.Item label="Temperature">
          {panel.temperature}
        </LabeledList.Item>
        <LabeledList.Item label="Drainage">{panel.drainage}</LabeledList.Item>
        <LabeledList.Item label="Savagery">{panel.savagery}</LabeledList.Item>
        <LabeledList.Item label="Evil">{panel.evil}</LabeledList.Item>
        {!!panel.home && (
          <LabeledList.Item label="Embark from">{panel.home}</LabeledList.Item>
        )}
      </LabeledList>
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
      <Box mt={1} bold>
        Neighbours within raid range
      </Box>
      {panel.neighbours.length === 0 ? (
        <Box color="label">Nobody lives nearby.</Box>
      ) : (
        <Table>
          {panel.neighbours.map((n) => (
            <Table.Row key={`${n.name}-${n.distance}`}>
              <Table.Cell color={n.hostile ? 'bad' : undefined}>
                {n.name}, {n.type}
                {n.civ ? ` of ${n.civ}` : ''}
              </Table.Cell>
              <Table.Cell collapsing textAlign="right">
                {n.distance} tiles
              </Table.Cell>
            </Table.Row>
          ))}
        </Table>
      )}
    </Section>
  );
};

const FindSite = () => {
  const { act, data } = useBackend<Data>();
  const [wants, setWants] = useState<string[]>(data.wants || []);
  return (
    <Section title="Find Site">
      {WANTS.map(([key, label]) => (
        <Button.Checkbox
          key={key}
          checked={wants.includes(key)}
          onClick={() =>
            setWants(
              wants.includes(key)
                ? wants.filter((w) => w !== key)
                : [...wants, key],
            )
          }
        >
          {label}
        </Button.Checkbox>
      ))}
      <Button icon="search" ml={1} onClick={() => act('find', { wants })}>
        Find
      </Button>
      {data.found.length > 0 && (
        <Box mt={1}>
          {data.found.map((tile) => (
            <Button
              key={`${tile.x}-${tile.y}`}
              selected={
                data.selected?.x === tile.x && data.selected?.y === tile.y
              }
              onClick={() => act('select', { x: tile.x, y: tile.y })}
            >
              {tile.x}, {tile.y}
            </Button>
          ))}
        </Box>
      )}
    </Section>
  );
};

export const _WorldMap = (props) => {
  const { act, data } = useBackend<Data>();
  const [layer, setLayer] = useState('biome');
  const [tab, setTab] = useState('site');
  const select = (x: number, y: number) => act('select', { x, y });
  return (
    <Window theme="dwarf" width={980} height={700}>
      <Window.Content scrollable>
        {!!data.stale && (
          <NoticeBox danger>
            The host has made a new world since this map was opened. Close it
            and open the World Map again.
          </NoticeBox>
        )}
        <Stack>
          <Stack.Item>
            <Section title={data.name}>
              <LayerButtons layer={layer} onLayer={setLayer} />
              <WorldCanvas
                world={data}
                layer={layer}
                fortresses={data.fortresses}
                found={data.found}
                selected={data.selected}
                onSelect={select}
              />
            </Section>
          </Stack.Item>
          <Stack.Item grow>
            <Tabs>
              <Tabs.Tab
                selected={tab === 'site'}
                onClick={() => setTab('site')}
              >
                Sites
              </Tabs.Tab>
              <Tabs.Tab
                selected={tab === 'legends'}
                onClick={() => setTab('legends')}
              >
                Legends
              </Tabs.Tab>
            </Tabs>
            {tab === 'site' ? (
              <>
                <FindSite />
                <SitePanel />
              </>
            ) : (
              <Section title={`${data.years} years of history`}>
                <Legends
                  world={data}
                  onSelect={(x, y) => {
                    select(x, y);
                    setTab('site');
                  }}
                />
              </Section>
            )}
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
