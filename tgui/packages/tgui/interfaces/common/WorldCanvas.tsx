import { useEffect, useMemo, useRef } from 'react';
import { Box, Button, Table } from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

export type Civ = {
  id: number;
  name: string;
  race: string;
  at_war: BooleanLike;
};

export type Site = {
  x: number;
  y: number;
  type: string;
  name: string;
  civ: number | null;
  slain?: BooleanLike;
  held?: BooleanLike;
};

export type Tile = { x: number; y: number };

export type Fortress = Tile & {
  name: string;
  owner: string;
  state: string;
};

export type HistoryEvent = {
  year: number;
  text: string;
  x: number | null;
  y: number | null;
};

/** A world as /datum/fortress_world/proc/map_data() sends it. */
export type WorldData = {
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
  volcanoes: Tile[];
  years: number;
  history: HistoryEvent[];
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
  human: [244, 176, 150],
  elf: [96, 224, 96],
  goblin: [224, 48, 48],
  kobold: [176, 112, 48],
  tower: [176, 64, 208],
  lair: [255, 140, 0],
  slain: [120, 120, 120],
  ruin: [40, 34, 30],
  held: [96, 176, 255],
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

const VOLCANO_COLOR = [255, 60, 20];

const LAYERS = [
  ['biome', 'Biomes'],
  ['elevation', 'Elevation'],
  ['rainfall', 'Rainfall'],
  ['temperature', 'Temperature'],
  ['savagery', 'Savagery'],
  ['evil', 'Evil'],
  ['civs', 'Civilizations'],
];

const mix = (low: number[], high: number[], t: number) =>
  low.map((v, i) => Math.round(v + (high[i] - v) * t));

const tileColor = (world: WorldData, layer: string, i: number) => {
  const biome = world.biome[i];
  if (layer === 'biome' || layer === 'civs') {
    const base = BIOME_COLORS[biome] || BIOME_COLORS.p;
    const water = world.water[i];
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
  const value = DIGITS.indexOf(world[layer][i]) / 35;
  const ramp = RAMPS[layer];
  return mix(ramp[0], ramp[1], value);
};

const siteColor = (world: WorldData, site: Site) => {
  if (site.type === 'lair') {
    return site.slain ? RACE_COLORS.slain : RACE_COLORS.lair;
  }
  if (site.type === 'ruin') {
    return RACE_COLORS.ruin;
  }
  if (site.held) {
    return RACE_COLORS.held;
  }
  if (!site.civ) {
    return RACE_COLORS.tower;
  }
  const civ = world.civs.find((c) => c.id === site.civ);
  return (civ && RACE_COLORS[civ.race]) || [255, 255, 255];
};

export const LayerButtons = (props: {
  layer: string;
  onLayer: (layer: string) => void;
}) => (
  <Box mb={1}>
    {LAYERS.map(([key, label]) => (
      <Button
        key={key}
        selected={props.layer === key}
        onClick={() => props.onLayer(key)}
      >
        {label}
      </Button>
    ))}
  </Box>
);

/** The land of a world as a picture with one pixel for each tile. */
const drawLand = (world: WorldData, layer: string) => {
  const land = document.createElement('canvas');
  land.width = world.width;
  land.height = world.height;
  const context = land.getContext('2d');
  if (!context) {
    return land;
  }
  const image = context.createImageData(world.width, world.height);
  for (let i = 0; i < world.width * world.height; i++) {
    const color = tileColor(world, layer, i);
    image.data[i * 4] = color[0];
    image.data[i * 4 + 1] = color[1];
    image.data[i * 4 + 2] = color[2];
    image.data[i * 4 + 3] = 255;
  }
  context.putImageData(image, 0, 0);
  return land;
};

type CanvasProps = {
  world: WorldData;
  layer: string;
  /** About how wide the longer side is drawn, in pixels. */
  size?: number;
  fortresses?: Fortress[];
  found?: Tile[];
  selected?: Tile | null;
  onSelect?: (x: number, y: number) => void;
};

/** Draws a world tile by tile, with its sites, volcanoes and fortresses on top. */
export const WorldCanvas = (props: CanvasProps) => {
  const {
    world,
    layer,
    size = 520,
    fortresses = [],
    found = [],
    selected,
    onSelect,
  } = props;
  const canvas = useRef<HTMLCanvasElement>(null);
  const land = useMemo(() => drawLand(world, layer), [world, layer]);
  const scale = Math.max(
    1,
    Math.floor(size / Math.max(world.width, world.height)),
  );

  useEffect(() => {
    const context = canvas.current?.getContext('2d');
    if (!context) {
      return;
    }
    context.imageSmoothingEnabled = false;
    context.drawImage(land, 0, 0, world.width * scale, world.height * scale);
    const mark = (x: number, y: number, fill: number[], part: number) => {
      const offset = (scale * (1 - part)) / 2;
      context.fillStyle = `rgb(${fill[0]}, ${fill[1]}, ${fill[2]})`;
      context.fillRect(
        (x - 1) * scale + offset,
        (y - 1) * scale + offset,
        Math.max(scale * part, 2),
        Math.max(scale * part, 2),
      );
    };
    for (const tile of world.volcanoes) {
      mark(tile.x, tile.y, VOLCANO_COLOR, 1.4);
    }
    const siteSize = layer === 'civs' ? 1.6 : 1;
    for (const site of world.sites) {
      mark(site.x, site.y, siteColor(world, site), siteSize);
    }
    for (const fortress of fortresses) {
      mark(fortress.x, fortress.y, [0, 0, 0], 2.8);
      mark(fortress.x, fortress.y, [255, 255, 255], 1.8);
    }
    context.lineWidth = 1;
    context.strokeStyle = 'rgb(255, 230, 0)';
    for (const tile of found) {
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
      width={world.width * scale}
      height={world.height * scale}
      style={{
        display: 'block',
        maxWidth: '100%',
        cursor: onSelect ? 'crosshair' : undefined,
        imageRendering: 'pixelated',
      }}
      onClick={(event) => {
        if (!onSelect) {
          return;
        }
        const box = event.currentTarget.getBoundingClientRect();
        onSelect(
          Math.floor(((event.clientX - box.left) / box.width) * world.width) +
            1,
          Math.floor(((event.clientY - box.top) / box.height) * world.height) +
            1,
        );
      }}
    />
  );
};

/** What happened in a world before play, newest first. */
export const Legends = (props: {
  world: WorldData;
  onSelect?: (x: number, y: number) => void;
}) => {
  const { world, onSelect } = props;
  if (!world.history.length) {
    return <Box color="label">Nobody has written this world down.</Box>;
  }
  return (
    <Table>
      {[...world.history].reverse().map((event, i) => (
        <Table.Row key={i}>
          <Table.Cell collapsing color="label" pr={1}>
            Year {event.year}
          </Table.Cell>
          <Table.Cell>{event.text}</Table.Cell>
          {!!onSelect && (
            <Table.Cell collapsing>
              {!!event.x && !!event.y && (
                <Button
                  icon="map-marker"
                  tooltip="Show the place on the map"
                  onClick={() => onSelect(event.x || 1, event.y || 1)}
                />
              )}
            </Table.Cell>
          )}
        </Table.Row>
      ))}
    </Table>
  );
};
