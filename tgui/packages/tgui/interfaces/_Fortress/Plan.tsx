import { PointerEvent, useEffect, useRef, useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  Section,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Nothing, sentence } from '../common/dwarf/parts';

type Rect = [number, number, number, number];

type Marked = {
  name: string;
  color: string;
  kind?: string;
  box: Rect;
};

type Plan = {
  /** The south-west corner of the map in the world. */
  x: number;
  y: number;
  z: number;
  storey: number;
  storey_name: string | null;
  width: number;
  height: number;
  /** A row of tiles a line, the northernmost first (plan_page.dm says what each letter is). */
  tiles: string[];
  marks: [number, number, string][];
  zones: Marked[];
  burrows: Marked[];
  people: [number, number, string][];
  marked: number;
  max_marks: number;
  max_box: number;
  max_zone: number;
  max_burrow: number;
  can: boolean;
};

type Data = {
  plan: Plan | null;
  zone_kinds: { name: string; kinds: string[] }[];
};

type Tool = 'dig' | 'channel' | 'chop' | 'clear' | 'stockpile' | 'zone' | 'burrow';

const TOOLS: { id: Tool; name: string; icon: string; how: string }[] = [
  {
    id: 'dig',
    name: 'Dig',
    icon: 'hammer',
    how: 'Drag over rock to have it dug out.',
  },
  {
    id: 'channel',
    name: 'Channel',
    icon: 'water',
    how: 'Drag over the floor where water should run.',
  },
  {
    id: 'chop',
    name: 'Fell trees',
    icon: 'tree',
    how: 'Drag over trees to have them felled.',
  },
  {
    id: 'clear',
    name: 'Clear marks',
    icon: 'eraser',
    how: 'Drag over marks to take them off.',
  },
  {
    id: 'stockpile',
    name: 'Stockpile',
    icon: 'boxes',
    how: 'Drag over the floor where the goods should go.',
  },
  {
    id: 'zone',
    name: 'Place or room',
    icon: 'door-open',
    how: 'Drag over the floor of the place or the room.',
  },
  {
    id: 'burrow',
    name: 'Burrow',
    icon: 'dungeon',
    how: 'Drag over where civilians should shelter.',
  },
];

const BURROW_COLORS = [
  '#5ea3e8',
  '#6fbf73',
  '#d9a441',
  '#c97bd1',
  '#e07a5f',
  '#4fb3a5',
];

/** Pixels a tile on the map. */
const TILE = 20;

const GROUND: Record<string, string> = {
  '?': '#0e0c0a',
  '#': '#2b2620',
  W: '#6d6358',
  '.': '#47403a',
  ',': '#3a4127',
  _: '#1a2026',
  u: '#23201d',
  '~': '#2c5069',
  '!': '#a8512a',
};

const SHADES = {
  dig: 'rgba(217, 168, 70, 0.55)',
  channel: 'rgba(80, 150, 215, 0.55)',
  chop: 'rgba(130, 190, 90, 0.6)',
  tree: '#5f8a3c',
  stairs: '#cbbfae',
  door: '#a8743c',
  thing: '#857a6d',
  you: '#ffd66b',
  dwarf: '#efe4d2',
  enemy: '#e8674a',
};

/** Another page can ask for the tool the map opens with. */
let nextTool: { tool: Tool; kind?: string } | null = null;

export const startPlanWith = (tool: Tool, kind?: string) => {
  nextTool = { tool, kind };
};

const circle = (
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  part: number,
) => {
  ctx.beginPath();
  ctx.arc((x + 0.5) * TILE, (y + 0.5) * TILE, TILE * part, 0, Math.PI * 2);
  ctx.fill();
};

const drawTile = (
  ctx: CanvasRenderingContext2D,
  tile: string,
  x: number,
  y: number,
) => {
  ctx.fillStyle = GROUND[tile] || GROUND['.'];
  ctx.fillRect(x * TILE, y * TILE, TILE, TILE);
  const left = x * TILE;
  const top = y * TILE;
  if (tile === 'T') {
    ctx.fillStyle = GROUND[','];
    ctx.fillRect(left, top, TILE, TILE);
    ctx.fillStyle = SHADES.tree;
    circle(ctx, x, y, 0.38);
  } else if (tile === '<') {
    ctx.fillStyle = SHADES.stairs;
    ctx.beginPath();
    ctx.moveTo(left + 4, top + TILE - 5);
    ctx.lineTo(left + TILE / 2, top + 5);
    ctx.lineTo(left + TILE - 4, top + TILE - 5);
    ctx.fill();
  } else if (tile === '+') {
    ctx.fillStyle = SHADES.door;
    ctx.fillRect(left + 3, top + 3, TILE - 6, TILE - 6);
  } else if (tile === 'o') {
    ctx.fillStyle = SHADES.thing;
    ctx.fillRect(left + 5, top + 5, TILE - 10, TILE - 10);
  }
};

const drawPerson = (
  ctx: CanvasRenderingContext2D,
  what: string,
  x: number,
  y: number,
) => {
  ctx.fillStyle = '#0b0908';
  circle(ctx, x, y, 0.42);
  ctx.fillStyle = SHADES[what] || SHADES.dwarf;
  if (what === 'enemy') {
    ctx.beginPath();
    ctx.moveTo((x + 0.5) * TILE, (y + 0.2) * TILE);
    ctx.lineTo((x + 0.76) * TILE, (y + 0.7) * TILE);
    ctx.lineTo((x + 0.24) * TILE, (y + 0.7) * TILE);
    ctx.fill();
    return;
  }
  circle(ctx, x, y, what === 'you' ? 0.32 : 0.26);
};

const drawPlan = (
  ctx: CanvasRenderingContext2D,
  plan: Plan,
  drawn: Rect | null,
) => {
  const { width, height, tiles } = plan;
  const column = (x: number) => x - plan.x;
  const row = (y: number) => plan.y + height - 1 - y;
  tiles.forEach((line, y) => {
    for (let x = 0; x < line.length; x++) {
      drawTile(ctx, line[x], x, y);
    }
  });
  // An edge between rock and what is dug out, so halls stand out from the rock around them.
  const solid = (x: number, y: number) => '#?'.includes(tiles[y]?.[x] || '?');
  ctx.fillStyle = '#7d7264';
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      if (x + 1 < width && solid(x, y) !== solid(x + 1, y)) {
        ctx.fillRect((x + 1) * TILE - 1, y * TILE, 2, TILE);
      }
      if (y + 1 < height && solid(x, y) !== solid(x, y + 1)) {
        ctx.fillRect(x * TILE, (y + 1) * TILE - 1, TILE, 2);
      }
    }
  }
  const frame = (box: Rect, color: string, fill: number) => {
    const [x1, y1, x2, y2] = box;
    const left = column(x1) * TILE;
    const top = row(y2) * TILE;
    const wide = (x2 - x1 + 1) * TILE;
    const high = (y2 - y1 + 1) * TILE;
    ctx.fillStyle = color;
    ctx.globalAlpha = fill;
    ctx.fillRect(left, top, wide, high);
    ctx.globalAlpha = 1;
    ctx.strokeStyle = color;
    ctx.lineWidth = 2;
    ctx.strokeRect(left + 1, top + 1, wide - 2, high - 2);
    return { left, top, wide };
  };
  const label = (name: string, left: number, top: number, wide: number) => {
    ctx.font = '11px Verdana, sans-serif';
    const x = Math.max(left, 0) + 4;
    const space = left + wide - x - 4;
    if (space < 24) {
      return;
    }
    let shown = name;
    while (shown.length > 1 && ctx.measureText(shown).width > space) {
      shown = shown.slice(0, -1);
    }
    const y = Math.max(top, 0) + 14;
    ctx.fillStyle = 'rgba(11, 9, 8, 0.75)';
    ctx.fillRect(x - 2, y - 11, ctx.measureText(shown).width + 4, 14);
    ctx.fillStyle = '#efe4d2';
    ctx.fillText(shown, x, y);
  };
  for (const burrow of plan.burrows) {
    ctx.setLineDash([8, 5]);
    const { left, top, wide } = frame(burrow.box, burrow.color, 0.08);
    ctx.setLineDash([]);
    label(burrow.name, left, top, wide);
  }
  for (const zone of plan.zones) {
    const { left, top, wide } = frame(zone.box, zone.color, 0.2);
    label(zone.name, left, top, wide);
  }
  for (const [x, y, kind] of plan.marks) {
    ctx.fillStyle = SHADES[kind] || SHADES.dig;
    ctx.fillRect(column(x) * TILE, row(y) * TILE, TILE, TILE);
  }
  for (const [x, y, what] of plan.people) {
    drawPerson(ctx, what, column(x), row(y));
  }
  if (drawn) {
    frame(drawn, '#ffd66b', 0.18);
  }
};

const Key = (props: { color: string; children: string }) => (
  <>
    <Box className="Plan__key" style={{ backgroundColor: props.color }} />
    {props.children}
  </>
);

export const PlanPage = () => {
  const { act, data } = useBackend<Data>();
  const { plan, zone_kinds = [] } = data;
  const [tool, setTool] = useState<Tool>(nextTool?.tool || 'dig');
  const [goods, setGoods] = useState('anything');
  const [zone, setZone] = useState(nextTool?.kind || 'bedroom');
  const [name, setName] = useState('');
  const [color, setColor] = useState(BURROW_COLORS[0]);
  const [drawn, setDrawn] = useState<Rect | null>(null);
  const [from, setFrom] = useState<[number, number] | null>(null);
  const canvas = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    nextTool = null;
  }, []);

  useEffect(() => {
    const ctx = canvas.current?.getContext('2d');
    if (ctx && plan) {
      drawPlan(ctx, plan, drawn);
    }
  }, [plan, drawn]);

  if (!plan) {
    return (
      <Section>
        <Nothing>There is nothing to see from here.</Nothing>
      </Section>
    );
  }

  const most =
    tool === 'burrow'
      ? plan.max_burrow
      : tool === 'stockpile' || tool === 'zone'
        ? plan.max_zone
        : plan.max_box;

  const tileAt = (event: PointerEvent<HTMLCanvasElement>) => {
    const box = event.currentTarget.getBoundingClientRect();
    const across = Math.floor(
      ((event.clientX - box.left) / box.width) * plan.width,
    );
    const down = Math.floor(
      ((event.clientY - box.top) / box.height) * plan.height,
    );
    const within = (value: number, size: number) =>
      Math.min(Math.max(value, 0), size - 1);
    return [
      plan.x + within(across, plan.width),
      plan.y + plan.height - 1 - within(down, plan.height),
    ] as [number, number];
  };

  /** The box from one corner to another, no longer than the tool may draw. */
  const boxTo = (start: [number, number], end: [number, number]): Rect => {
    const reach = (a: number, b: number) =>
      a + Math.min(Math.max(b - a, 1 - most), most - 1);
    const x = reach(start[0], end[0]);
    const y = reach(start[1], end[1]);
    return [
      Math.min(start[0], x),
      Math.min(start[1], y),
      Math.max(start[0], x),
      Math.max(start[1], y),
    ];
  };

  const stop = () => {
    setFrom(null);
    setDrawn(null);
  };

  const finish = (event: PointerEvent<HTMLCanvasElement>) => {
    if (!from) {
      return;
    }
    const [x1, y1, x2, y2] = boxTo(from, tileAt(event));
    stop();
    const isZone = tool === 'stockpile' || tool === 'zone';
    act('plan_box', {
      tool: isZone ? 'zone' : tool,
      x1,
      y1,
      x2,
      y2,
      z: plan.z,
      storey: plan.storey,
      kind: tool === 'stockpile' ? goods : zone,
      name: name.trim(),
      color,
    });
    if (isZone || tool === 'burrow') {
      setName('');
    }
  };

  const chosen = TOOLS.find((entry) => entry.id === tool);
  const kindsOf = (stockpile: boolean) =>
    zone_kinds
      .filter((group) => (group.name === 'Stockpiles') === stockpile)
      .flatMap((group) => group.kinds)
      .map((kind) => ({ displayText: sentence(kind), value: kind }));

  return (
    <>
      {plan.can ? (
        <>
          <Box className="Choices">
            {TOOLS.map((entry) => (
              <Button
                key={entry.id}
                icon={entry.icon}
                selected={entry.id === tool}
                onClick={() => setTool(entry.id)}
              >
                {entry.name}
              </Button>
            ))}
          </Box>
          <Box className="Form Plan__form">
            {tool === 'stockpile' && (
              <Dropdown
                width="13rem"
                selected={sentence(goods)}
                options={kindsOf(true)}
                onSelected={setGoods}
              />
            )}
            {tool === 'zone' && (
              <Dropdown
                width="13rem"
                selected={sentence(zone)}
                options={kindsOf(false)}
                onSelected={setZone}
              />
            )}
            {(tool === 'stockpile' || tool === 'zone' || tool === 'burrow') && (
              <Input
                width="13rem"
                value={name}
                maxLength={32}
                placeholder="Name, if you like"
                onChange={setName}
              />
            )}
            {tool === 'burrow' &&
              BURROW_COLORS.map((entry) => (
                <Box
                  key={entry}
                  className={`Swatch${entry === color ? ' Swatch--chosen' : ''}`}
                  style={{ backgroundColor: entry }}
                  onClick={() => setColor(entry)}
                />
              ))}
            <Box className="Form__grow" color="label">
              {drawn
                ? `${drawn[2] - drawn[0] + 1} by ${drawn[3] - drawn[1] + 1} tiles`
                : chosen?.how}
            </Box>
          </Box>
        </>
      ) : (
        <NoticeBox info>
          Only the leader and the manager mark out work.
        </NoticeBox>
      )}
      <canvas
        ref={canvas}
        className="Plan"
        width={plan.width * TILE}
        height={plan.height * TILE}
        onPointerDown={(event) => {
          if (!plan.can || event.button) {
            return;
          }
          event.currentTarget.setPointerCapture(event.pointerId);
          const start = tileAt(event);
          setFrom(start);
          setDrawn(boxTo(start, start));
        }}
        onPointerMove={(event) => from && setDrawn(boxTo(from, tileAt(event)))}
        onPointerUp={finish}
        onPointerCancel={stop}
      />
      <Box mt={1} color="label">
        <Key color={SHADES.you}>you</Key>
        <Key color={SHADES.dwarf}>dwarves</Key>
        <Key color={SHADES.enemy}>enemies</Key>
        <Key color={GROUND['#']}>rock</Key>
        <Key color={GROUND['?']}>not seen yet</Key>
        <Key color={SHADES.dig}>to dig</Key>
        <Key color={SHADES.channel}>to channel</Key>
        <Key color={SHADES.chop}>to fell</Key>
      </Box>
      <Box mt={0.5} color="label">
        {plan.storey_name ? `${sentence(plan.storey_name)}. ` : ''}
        {plan.marked} of {plan.max_marks} marks used.
      </Box>
    </>
  );
};
