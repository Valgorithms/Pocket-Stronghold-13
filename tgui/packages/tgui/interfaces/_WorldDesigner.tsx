import { useState } from 'react';
import {
  Box,
  Button,
  Input,
  LabeledList,
  NoticeBox,
  NumberInput,
  Section,
  Tabs,
  TextArea,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Chip, Line, Nothing, plural } from './common/dwarf/parts';
import {
  LayerButtons,
  Legends,
  WorldCanvas,
  WorldData,
} from './common/WorldCanvas';

type Setting = {
  id: string;
  group: string;
  label: string;
  min: number;
  max: number;
  help: string;
  choices: string[] | null;
};

type Made = {
  name: string;
  seed: number;
  width: number;
  height: number;
  civs: number;
  sites: number;
  years: number;
};

type Data = {
  settings: Setting[];
  builtin: string[];
  map: WorldData | null;
  title: string;
  name: string | null;
  values: Record<string, number>;
  levels: Record<string, number>;
  refusal: string | null;
  presets: string[];
  report: string[];
  busy: BooleanLike;
  stage: string | null;
  exported: string | null;
  current: string | null;
  made: Made | null;
};

const SIZES: [number, string][] = [
  [17, 'Pocket'],
  [33, 'Smaller'],
  [65, 'Small'],
  [129, 'Medium'],
  [257, 'Large'],
];

const YEARS = [5, 125, 250, 550, 1000];

const LEVELS = ['Very low', 'Low', 'Medium', 'High', 'Very high'];

const MINERALS = ['Very rare', 'Rare', 'Sparse', 'Frequent', 'Everywhere'];

const BASICS: [string, string, string[]][] = [
  ['civilizations', 'Peoples', LEVELS],
  ['sites', 'Settlements', LEVELS],
  ['beasts', 'Beasts', LEVELS],
  ['savagery', 'Savagery', LEVELS],
  ['minerals', 'Minerals', MINERALS],
];

/** One of a few, side by side. */
function OneOf<T>(props: {
  options: [T, string][];
  chosen: T | null;
  onPick: (option: T) => void;
}) {
  return (
    <Box className="Choices">
      {props.options.map(([option, name]) => (
        <Button
          key={name}
          selected={option === props.chosen}
          onClick={() => props.onPick(option)}
        >
          {name}
        </Button>
      ))}
    </Box>
  );
}

const SimplePage = () => {
  const { act, data } = useBackend<Data>();
  const { values, levels } = data;
  return (
    <Section>
      <LabeledList>
        <LabeledList.Item
          label="Size"
          tooltip="Also sets the peoples, settlements and beasts to suit"
        >
          <OneOf
            options={SIZES}
            chosen={values.width === values.height ? values.width : null}
            onPick={(tiles) => act('basic', { what: 'size', level: tiles })}
          />
        </LabeledList.Item>
        <LabeledList.Item label="Years of history">
          <OneOf
            options={YEARS.map((years) => [years, `${years}`])}
            chosen={values.end_year}
            onPick={(years) => act('set', { id: 'end_year', value: years })}
          />
        </LabeledList.Item>
        {BASICS.map(([what, label, names]) => (
          <LabeledList.Item key={what} label={label}>
            <OneOf
              options={names.map((name, i) => [i + 1, name])}
              chosen={levels[what]}
              onPick={(level) => act('basic', { what, level })}
            />
          </LabeledList.Item>
        ))}
      </LabeledList>
    </Section>
  );
};

const SettingLine = (props: { setting: Setting; showGroup: boolean }) => {
  const { act, data } = useBackend<Data>();
  const { setting, showGroup } = props;
  const { choices, min, max } = setting;
  const value = data.values[setting.id];
  const set = (to: number) => act('set', { id: setting.id, value: to });
  return (
    <Line
      name={
        <>
          {setting.label}
          {!!showGroup && <Chip tone="quiet">{setting.group}</Chip>}
        </>
      }
      text={setting.help}
      buttons={
        choices ? (
          choices.map(
            (choice, i) =>
              i >= min && (
                <Button
                  key={choice}
                  selected={value === i}
                  onClick={() => set(i)}
                >
                  {choice}
                </Button>
              ),
          )
        ) : (
          <>
            <Box className="Designer__range">
              {min} to {max}
            </Box>
            <NumberInput
              value={value}
              minValue={min}
              maxValue={max}
              step={1}
              width="5rem"
              onChange={set}
            />
          </>
        )
      }
    />
  );
};

const EverythingPage = () => {
  const { data } = useBackend<Data>();
  const { settings } = data;
  const groups = Array.from(new Set(settings.map((one) => one.group)));
  const [group, setGroup] = useState(groups[0]);
  const [search, setSearch] = useState('');
  const wanted = search.trim().toLowerCase();
  const shown = settings.filter((one) =>
    wanted
      ? `${one.label} ${one.help}`.toLowerCase().includes(wanted)
      : one.group === group,
  );
  return (
    <Section>
      <Input
        fluid
        mb={1}
        placeholder="Search every setting"
        value={search}
        onChange={setSearch}
      />
      {!wanted && (
        <Box mb={1}>
          <OneOf
            options={groups.map((name) => [name, name])}
            chosen={group}
            onPick={setGroup}
          />
        </Box>
      )}
      {shown.map((one) => (
        <SettingLine key={one.id} setting={one} showGroup={!!wanted} />
      ))}
      {!shown.length && <Nothing>No setting by that name.</Nothing>}
    </Section>
  );
};

const PresetPage = () => {
  const { act, data } = useBackend<Data>();
  const [name, setName] = useState('');
  return (
    <>
      <Section title="Yours">
        {!data.presets.length && <Nothing>You have kept none yet.</Nothing>}
        {data.presets.map((preset) => (
          <Line
            key={preset}
            icon="globe"
            name={preset}
            buttons={
              <>
                <Button
                  selected={data.title === preset}
                  onClick={() => act('load', { preset })}
                >
                  Load
                </Button>
                <Button.Confirm
                  icon="trash"
                  tooltip="Throw it away"
                  onClick={() => act('delete', { preset })}
                />
              </>
            }
          />
        ))}
        <Box className="Designer__keep">
          <Input
            placeholder="A name for the settings as they are now"
            value={name}
            onChange={setName}
          />
          <Button
            icon="save"
            disabled={!name.trim()}
            onClick={() => {
              act('save', { preset: name });
              setName('');
            }}
          >
            Keep them
          </Button>
        </Box>
      </Section>
      <Section title="From Dwarf Fortress">
        <Box className="Gestures Gestures--wide">
          {data.builtin.map((preset) => (
            <Button
              key={preset}
              selected={data.title === preset}
              onClick={() => act('load', { preset })}
            >
              {preset}
            </Button>
          ))}
        </Box>
      </Section>
    </>
  );
};

const TextPage = () => {
  const { act, data } = useBackend<Data>();
  const [text, setText] = useState('');
  return (
    <>
      <Section title="Bring settings from Dwarf Fortress">
        <TextArea
          fluid
          height="10rem"
          placeholder="Paste one set of settings from Dwarf Fortress's world_gen.txt. What changes nothing here is left out and named."
          value={text}
          onChange={setText}
        />
        <Button
          icon="paste"
          mt={1}
          disabled={!text.trim()}
          onClick={() => {
            act('paste', { text });
            setText('');
          }}
        >
          Load them
        </Button>
      </Section>
      <Section
        title="Take these settings to Dwarf Fortress"
        buttons={
          <Button icon="file-export" onClick={() => act('export')}>
            Write them out
          </Button>
        }
      >
        {data.exported ? (
          <TextArea fluid height="14rem" value={data.exported} />
        ) : (
          <Nothing>They can be copied into world_gen.txt.</Nothing>
        )}
      </Section>
    </>
  );
};

const PAGES: [string, () => React.JSX.Element][] = [
  ['Simple', SimplePage],
  ['Every setting', EverythingPage],
  ['Presets', PresetPage],
  ['world_gen.txt', TextPage],
];

const MadeWorld = (props: { made: Made; map: WorldData }) => {
  const { act, data } = useBackend<Data>();
  const { made, map } = props;
  const [layer, setLayer] = useState('biome');
  const [told, setTold] = useState(false);
  return (
    <Section
      title={made.name}
      buttons={
        <Button.Confirm
          icon="check"
          color="good"
          confirmContent="Really put it in play?"
          disabled={!!data.busy}
          tooltip="New embarks go to this world. Fortresses already founded keep their sites."
          onClick={() => act('use')}
        >
          Use this world
        </Button.Confirm>
      }
    >
      <Box className="Depot__chips">
        <Chip>
          {made.width} by {made.height} tiles
        </Chip>
        <Chip>{plural(made.civs, 'people')}</Chip>
        <Chip>{plural(made.sites, 'settlement')}</Chip>
        <Chip>{made.years} years of history</Chip>
        <Chip tone="quiet">seed {made.seed}</Chip>
      </Box>
      <Tabs>
        <Tabs.Tab selected={!told} onClick={() => setTold(false)}>
          Map
        </Tabs.Tab>
        <Tabs.Tab selected={told} onClick={() => setTold(true)}>
          Legends
        </Tabs.Tab>
      </Tabs>
      {told ? (
        <Legends world={map} />
      ) : (
        <Box className="Designer__map">
          <LayerButtons layer={layer} onLayer={setLayer} />
          <WorldCanvas world={map} layer={layer} size={500} />
        </Box>
      )}
    </Section>
  );
};

const NextWorld = () => {
  const { act, data } = useBackend<Data>();
  const { made, map, busy, refusal, report = [] } = data;
  return (
    <>
      <Button
        fluid
        mb={1}
        className="Button--big"
        icon="globe"
        disabled={!!busy || !!refusal}
        onClick={() => act('make')}
      >
        {made ? 'Make another world' : 'Make a world'}
      </Button>
      {!!refusal && (
        <NoticeBox danger>
          These settings can&apos;t make a world: {refusal}.
        </NoticeBox>
      )}
      {!!busy && (
        <NoticeBox info>{data.stage || 'A world is being made.'}</NoticeBox>
      )}
      {report.length > 0 && (
        <Box className="Fold Designer__report">
          {report.map((line, i) => (
            <Box key={i}>{line}</Box>
          ))}
        </Box>
      )}
      {!!made && !!map && <MadeWorld made={made} map={map} />}
      {!made && !busy && (
        <Nothing>
          Make a world to see its map and its legends. Players stay in the
          present one until you use the new one.
        </Nothing>
      )}
    </>
  );
};

/** Where a host designs the next world: the settings on the left, what they make on the right. */
export const _WorldDesigner = () => {
  const { act, data } = useBackend<Data>();
  const [opened, setOpened] = useState(0);
  const [, Page] = PAGES[opened];
  return (
    <Window theme="dwarf" width={1080} height={760}>
      <Window.Content scrollable>
        <Box className="Designer">
          <Box className="Designer__settings">
            <Section
              title={data.title}
              buttons={<Chip>in play: {data.current || 'no world'}</Chip>}
            >
              <Input
                fluid
                placeholder="The world's name, or nothing for one it finds itself"
                maxLength={32}
                value={data.name || ''}
                onBlur={(name) => act('name', { name })}
              />
            </Section>
            <Tabs>
              {PAGES.map(([name], i) => (
                <Tabs.Tab
                  key={name}
                  selected={i === opened}
                  onClick={() => setOpened(i)}
                >
                  {name}
                </Tabs.Tab>
              ))}
            </Tabs>
            <Page />
          </Box>
          <Box className="Designer__world">
            <NextWorld />
          </Box>
        </Box>
      </Window.Content>
    </Window>
  );
};
