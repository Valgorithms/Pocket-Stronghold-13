import { useEffect, useRef, useState } from 'react';
import {
  Box,
  Button,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
  Table,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Civ = {
  id: number;
  name: string;
  race: string;
  at_war: boolean;
};

type Site = {
  x: number;
  y: number;
  type: string;
  name: string;
  civ: number | null;
  slain?: boolean;
};

type Fortress = {
  x: number;
  y: number;
  name: string;
  owner: string;
  state: string;
};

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
};

type Data = {
  name: string;
  width: number;
  height: number;
  biome: string;
  water: string;
  elevation: string;
  rainfall: string;
  temperature: string;
  savagery: string;
  evil: string;
  civs: Civ[];
  sites: Site[];
  fortresses: Fortress[];
  found: { x: number; y: number }[];
  wants: string[];
  can_embark: boolean;
  stale: boolean;
  selected: Panel | null;
};

const DIGITS = '0123456789abcdefghijklmnopqrstuvwxyz';

const BIOME_COLORS = {
  o: [43, 79, 122],
  m: [138, 138, 138],
  g: [232, 244, 248],
  t: [168, 184, 160],
  d: [217, 194, 122],
  w: [79, 111, 74],
  f: [47, 107, 47],
  p: [127, 174, 79],
  h: [154, 138, 90],
};

const RACE_COLORS = {
  dwarf: [224, 176, 64],
  human: [240, 240, 240],
  elf: [96, 224, 96],
  goblin: [224, 48, 48],
  kobold: [176, 112, 48],
  tower: [176, 64, 208],
  lair: [255, 140, 0],
  slain: [120, 120, 120],
};

// Low and high colours for the number layers.
const RAMPS = {
  elevation: [
    [40, 90, 40],
    [250, 250, 250],
  ],
  rainfall: [
    [200, 170, 110],
    [40, 90, 220],
  ],
  temperature: [
    [60, 110, 230],
    [230, 60, 40],
  ],
  savagery: [
    [90, 160, 90],
    [200, 40, 40],
  ],
  evil: [
    [235, 235, 235],
    [110, 20, 140],
  ],
};

const LAYERS = [
  ['biome', 'Biomes'],
  ['elevation', 'Elevation'],
  ['rainfall', 'Rainfall'],
  ['temperature', 'Temperature'],
  ['savagery', 'Savagery'],
  ['evil', 'Evil'],
  ['civs', 'Civilizations'],
];

const WANTS = [
  ['river', 'A river'],
  ['wooded', 'Woods'],
  ['mountain', 'Mountains'],
  ['calm', 'Calm'],
  ['warm', 'Warm'],
  ['far_from_enemies', 'Far from enemies'],
];

const mix = (low: number[], high: number[], t: number) =>
  low.map((v, i) => Math.round(v + (high[i] - v) * t));

const tileColor = (data: Data, layer: string, i: number) => {
  const biome = data.biome[i];
  if (layer === 'biome' || layer === 'civs') {
    const base = BIOME_COLORS[biome] || BIOME_COLORS.p;
    const water = data.water[i];
    let color = base;
    if (water === 'L') {
      color = [58, 111, 181];
    } else if (water === '3' || water === '2') {
      color = [58, 123, 213];
    } else if (water === '1') {
      color = mix(base, [58, 123, 213], 0.5);
    }
    return layer === 'civs' ? mix(color, [60, 60, 60], 0.5) : color;
  }
  if (biome === 'o' && layer !== 'elevation') {
    return BIOME_COLORS.o;
  }
  const value = DIGITS.indexOf(data[layer][i]) / 35;
  const ramp = RAMPS[layer];
  return mix(ramp[0], ramp[1], value);
};

const siteColor = (data: Data, site: Site) => {
  if (site.type === 'lair') {
    return site.slain ? RACE_COLORS.slain : RACE_COLORS.lair;
  }
  if (!site.civ) {
    return RACE_COLORS.tower;
  }
  const civ = data.civs.find((c) => c.id === site.civ);
  return (civ && RACE_COLORS[civ.race]) || [255, 255, 255];
};

const MapCanvas = (props: { layer: string }) => {
  const { act, data } = useBackend<Data>();
  const { layer } = props;
  const canvas = useRef<HTMLCanvasElement>(null);
  const scale = Math.max(
    2,
    Math.floor(520 / Math.max(data.width, data.height)),
  );
  const selected = data.selected;

  useEffect(() => {
    const element = canvas.current;
    if (!element) {
      return;
    }
    const context = element.getContext('2d');
    if (!context) {
      return;
    }
    const image = context.createImageData(
      data.width * scale,
      data.height * scale,
    );
    for (let y = 0; y < data.height; y++) {
      for (let x = 0; x < data.width; x++) {
        const color = tileColor(data, layer, y * data.width + x);
        for (let dy = 0; dy < scale; dy++) {
          for (let dx = 0; dx < scale; dx++) {
            const p =
              ((y * scale + dy) * data.width * scale + x * scale + dx) * 4;
            image.data[p] = color[0];
            image.data[p + 1] = color[1];
            image.data[p + 2] = color[2];
            image.data[p + 3] = 255;
          }
        }
      }
    }
    context.putImageData(image, 0, 0);
    const mark = (x: number, y: number, fill: number[], size: number) => {
      const offset = (scale * (1 - size)) / 2;
      context.fillStyle = `rgb(${fill[0]}, ${fill[1]}, ${fill[2]})`;
      context.fillRect(
        (x - 1) * scale + offset,
        (y - 1) * scale + offset,
        Math.max(scale * size, 2),
        Math.max(scale * size, 2),
      );
    };
    const siteSize = layer === 'civs' ? 1.6 : 1;
    for (const site of data.sites) {
      mark(site.x, site.y, siteColor(data, site), siteSize);
    }
    for (const fortress of data.fortresses) {
      mark(fortress.x, fortress.y, [0, 0, 0], 1.8);
      mark(fortress.x, fortress.y, [255, 255, 255], 1);
    }
    context.lineWidth = 1;
    context.strokeStyle = 'rgb(255, 230, 0)';
    for (const tile of data.found) {
      context.strokeRect(
        (tile.x - 1) * scale - 1,
        (tile.y - 1) * scale - 1,
        scale + 2,
        scale + 2,
      );
    }
    if (selected) {
      context.lineWidth = 2;
      context.strokeStyle = 'rgb(255, 40, 40)';
      context.strokeRect(
        (selected.x - 1) * scale - 2,
        (selected.y - 1) * scale - 2,
        scale + 4,
        scale + 4,
      );
    }
  });

  return (
    <canvas
      ref={canvas}
      width={data.width * scale}
      height={data.height * scale}
      style={{ cursor: 'crosshair', imageRendering: 'pixelated' }}
      onClick={(event) => {
        const box = event.currentTarget.getBoundingClientRect();
        const x = Math.floor((event.clientX - box.left) / scale) + 1;
        const y = Math.floor((event.clientY - box.top) / scale) + 1;
        act('select', { x, y });
      }}
    />
  );
};

const SitePanel = () => {
  const { act, data } = useBackend<Data>();
  const panel = data.selected;
  if (!panel) {
    return (
      <Section title="Site">
        <Box color="label">
          Click a tile to see it, or use Find Site. White squares are
          fortresses, coloured dots are the sites of other peoples.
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
  const { data } = useBackend<Data>();
  const [layer, setLayer] = useState('biome');
  return (
    <Window theme="dwarf" width={980} height={700}>
      <Window.Content scrollable>
        {data.stale && (
          <NoticeBox danger>
            The host has made a new world since this map was opened. Close it
            and open the World Map again.
          </NoticeBox>
        )}
        <Stack>
          <Stack.Item>
            <Section title={data.name}>
              <Box mb={1}>
                {LAYERS.map(([key, label]) => (
                  <Button
                    key={key}
                    selected={layer === key}
                    onClick={() => setLayer(key)}
                  >
                    {label}
                  </Button>
                ))}
              </Box>
              <MapCanvas layer={layer} />
            </Section>
          </Stack.Item>
          <Stack.Item grow>
            <FindSite />
            <SitePanel />
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
