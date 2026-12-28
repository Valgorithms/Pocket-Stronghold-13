import { useState } from 'react';
import {
  Box,
  Button,
  Input,
  LabeledList,
  NoticeBox,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Line, Nothing, sentence } from '../common/dwarf/parts';
import {
  Fortress,
  LayerButtons,
  Legends,
  Tile,
  WorldCanvas,
  WorldData,
} from '../common/WorldCanvas';

type Neighbour = {
  name: string;
  type: string;
  distance: number;
  civ: string | null;
  hostile: boolean;
};

type Panel = Tile & {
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
  /** What evil land does to whoever settles there. */
  evil_land?: string[];
};

type Data = {
  /** The world is still being made. */
  making: boolean;
  map: WorldData | null;
  fortresses: Fortress[];
  found: (Tile & { text: string })[];
  wants: string[];
  suggestion: string;
  refusal: string | null;
  allow_private: boolean;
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

/** 0 to 100 in words. */
const inWords = (value: number) =>
  ['very low', 'low', 'middling', 'high', 'very high'][
    Math.min(Math.floor(value / 20), 4)
  ];

/** The picture of the world with its layers, on the left of the World and Adventure pages. */
export const WorldPicture = (props: {
  map: WorldData;
  fortresses: Fortress[];
  marked: Tile[];
  selected: Tile | null;
  onSelect: (x: number, y: number) => void;
}) => {
  const [layer, setLayer] = useState('biome');
  return (
    <Box className="Atlas__map">
      <WorldCanvas
        world={props.map}
        layer={layer}
        size={470}
        fortresses={props.fortresses}
        found={props.marked}
        selected={props.selected}
        onSelect={props.onSelect}
      />
      <Box mt={0.75}>
        <LayerButtons layer={layer} onLayer={setLayer} />
      </Box>
    </Box>
  );
};

const FindSite = () => {
  const { act, data } = useBackend<Data>();
  const [wants, setWants] = useState<string[]>(data.wants);
  const { selected } = data;
  return (
    <Section title="Find a site">
      <Box className="Choices">
        {WANTS.map(([key, label]) => (
          <Button.Checkbox
            key={key}
            checked={wants.includes(key)}
            onClick={() =>
              setWants(
                wants.includes(key)
                  ? wants.filter((want) => want !== key)
                  : [...wants, key],
              )
            }
          >
            {label}
          </Button.Checkbox>
        ))}
        <Button icon="search" onClick={() => act('find', { wants })}>
          Find
        </Button>
      </Box>
      {data.found.length > 0 && (
        <Box className="Fold Atlas__found">
          {data.found.map(({ x, y, text }) => (
            <Button
              key={`${x} ${y}`}
              fluid
              ellipsis
              selected={selected?.x === x && selected?.y === y}
              onClick={() => act('select', { x, y })}
            >
              {sentence(text)}
            </Button>
          ))}
        </Box>
      )}
    </Section>
  );
};

const Settle = (props: { panel: Panel }) => {
  const { act, data } = useBackend<Data>();
  const [name, setName] = useState(data.suggestion);
  const [open, setOpen] = useState(true);
  const refusal = props.panel.refusal || data.refusal;
  if (refusal) {
    return <Box color="average">{refusal}</Box>;
  }
  return (
    <>
      <LabeledList>
        <LabeledList.Item label="Name">
          <Input fluid maxLength={32} value={name} onChange={setName} />
        </LabeledList.Item>
        {!!data.allow_private && (
          <LabeledList.Item label="Who may join">
            <Box className="Choices">
              <Button selected={open} onClick={() => setOpen(true)}>
                Anyone
              </Button>
              <Button selected={!open} onClick={() => setOpen(false)}>
                Only players you approve
              </Button>
            </Box>
          </LabeledList.Item>
        )}
      </LabeledList>
      <Button
        fluid
        mt={1}
        icon="box-open"
        color="good"
        textAlign="center"
        disabled={!name.trim()}
        onClick={() => act('pack', { name, public: open })}
      >
        Pack the wagon for this site
      </Button>
    </>
  );
};

const SitePanel = () => {
  const { data } = useBackend<Data>();
  const panel = data.selected;
  if (!panel) {
    return (
      <Section title="The site">
        <Nothing>
          Click a place on the map, or say what you are looking for. White
          squares are fortresses, coloured dots the homes of other peoples and
          red squares volcanoes.
        </Nothing>
      </Section>
    );
  }
  return (
    <>
      <Section title={sentence(panel.description)}>
        {!!panel.site && <NoticeBox info>{panel.site}</NoticeBox>}
        {!!panel.fortress && <NoticeBox>{panel.fortress}</NoticeBox>}
        <Settle key={data.suggestion} panel={panel} />
      </Section>
      <Section title="The land">
        <LabeledList>
          <LabeledList.Item label="River">{panel.river}</LabeledList.Item>
          <LabeledList.Item label="Trees">
            {inWords(panel.trees)}
          </LabeledList.Item>
          <LabeledList.Item label="Height">
            {inWords(panel.elevation)}
          </LabeledList.Item>
          <LabeledList.Item label="Rain">
            {inWords(panel.rainfall)}
          </LabeledList.Item>
          <LabeledList.Item label="Warmth">
            {inWords(panel.temperature)}
          </LabeledList.Item>
          <LabeledList.Item label="Drainage">
            {inWords(panel.drainage)}
          </LabeledList.Item>
          <LabeledList.Item label="Savagery">
            {inWords(panel.savagery)}
          </LabeledList.Item>
          <LabeledList.Item label="Evil">
            {inWords(panel.evil)}
          </LabeledList.Item>
          {!!panel.home && (
            <LabeledList.Item label="You come from">
              {panel.home}
            </LabeledList.Item>
          )}
        </LabeledList>
      </Section>
      {!!panel.evil_land?.length && (
        <Section title="Evil land">
          {panel.evil_land.map((line) => (
            <Line key={line} name={line} />
          ))}
        </Section>
      )}
      <Section title="Neighbours who may come to your gates">
        {panel.neighbours.length === 0 && (
          <Nothing>Nobody lives nearby.</Nothing>
        )}
        {panel.neighbours.map((n) => (
          <Line
            key={`${n.name} ${n.distance}`}
            icon={n.hostile ? 'skull-crossbones' : 'home'}
            iconColor={n.hostile ? 'bad' : undefined}
            name={n.name}
            text={`${sentence(n.type)}${n.civ ? ` of ${n.civ}` : ''}, ${n.distance} tiles away${n.hostile ? ', hostile' : ''}`}
          />
        ))}
      </Section>
      {panel.told.length > 0 && (
        <Section title="What is told of this place">
          {panel.told.map((line) => (
            <Line key={line} name={line} />
          ))}
        </Section>
      )}
    </>
  );
};

export const WorldPage = () => {
  const { act, data } = useBackend<Data>();
  const [tab, setTab] = useState('site');
  const { map } = data;
  if (data.making || !map) {
    return (
      <Nothing>
        The world is still being made. It shows up here in a moment.
      </Nothing>
    );
  }
  const select = (x: number, y: number) => act('select', { x, y });
  return (
    <Box className="Atlas">
      <WorldPicture
        map={map}
        fortresses={data.fortresses}
        marked={data.found}
        selected={data.selected}
        onSelect={select}
      />
      <Box className="Atlas__side">
        <Tabs>
          <Tabs.Tab selected={tab === 'site'} onClick={() => setTab('site')}>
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
          <Section title={`${map.years} years of ${map.name}`}>
            <Legends
              world={map}
              onSelect={(x, y) => {
                select(x, y);
                setTab('site');
              }}
            />
          </Section>
        )}
      </Box>
    </Box>
  );
};
