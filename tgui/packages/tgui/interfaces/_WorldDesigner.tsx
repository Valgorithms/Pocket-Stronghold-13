import { useState } from 'react';
import {
  Box,
  Button,
  Input,
  LabeledList,
  NoticeBox,
  NumberInput,
  Section,
  Stack,
  Tabs,
  TextArea,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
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
  working: BooleanLike;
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
  ['civilizations', 'Civilizations', LEVELS],
  ['sites', 'Most sites', LEVELS],
  ['beasts', 'Beasts', LEVELS],
  ['savagery', 'Savagery', LEVELS],
  ['minerals', 'Minerals', MINERALS],
];

const BasicPage = () => {
  const { act, data } = useBackend<Data>();
  const { values, levels } = data;
  return (
    <Section title="Basic">
      <LabeledList>
        <LabeledList.Item label="World size">
          {SIZES.map(([tiles, label]) => (
            <Button
              key={tiles}
              selected={values.width === tiles && values.height === tiles}
              tooltip={`${tiles}x${tiles} tiles. Also resets civilizations, sites and beasts to suit.`}
              onClick={() => act('basic', { what: 'size', level: tiles })}
            >
              {label}
            </Button>
          ))}
        </LabeledList.Item>
        <LabeledList.Item label="History">
          {YEARS.map((years) => (
            <Button
              key={years}
              selected={values.end_year === years}
              onClick={() => act('set', { id: 'end_year', value: years })}
            >
              {years} years
            </Button>
          ))}
        </LabeledList.Item>
        {BASICS.map(([what, label, names]) => (
          <LabeledList.Item key={what} label={label}>
            {names.map((name, i) => (
              <Button
                key={name}
                selected={levels[what] === i + 1}
                onClick={() => act('basic', { what, level: i + 1 })}
              >
                {name}
              </Button>
            ))}
          </LabeledList.Item>
        ))}
      </LabeledList>
    </Section>
  );
};

const SettingRow = (props: { setting: Setting }) => {
  const { act, data } = useBackend<Data>();
  const { setting } = props;
  const value = data.values[setting.id];
  const set = (to: number) => act('set', { id: setting.id, value: to });
  const { choices } = setting;
  return (
    <LabeledList.Item label={setting.label} tooltip={setting.help}>
      {!choices && (
        <NumberInput
          value={value}
          minValue={setting.min}
          maxValue={setting.max}
          step={1}
          width="70px"
          onChange={set}
        />
      )}
      {!!choices &&
        choices.map(
          (choice, i) =>
            i >= setting.min && (
              <Button
                key={choice}
                selected={value === i}
                onClick={() => set(i)}
              >
                {choice}
              </Button>
            ),
        )}
    </LabeledList.Item>
  );
};

const AdvancedPage = () => {
  const { data } = useBackend<Data>();
  const groups = Array.from(new Set(data.settings.map((s) => s.group)));
  const [group, setGroup] = useState(groups[0]);
  return (
    <Section title="Advanced">
      <Box mb={1}>
        {groups.map((name) => (
          <Button
            key={name}
            selected={group === name}
            onClick={() => setGroup(name)}
          >
            {name}
          </Button>
        ))}
      </Box>
      <LabeledList>
        {data.settings
          .filter((s) => s.group === group)
          .map((s) => (
            <SettingRow key={s.id} setting={s} />
          ))}
      </LabeledList>
    </Section>
  );
};

const PresetPage = () => {
  const { act, data } = useBackend<Data>();
  const [name, setName] = useState('');
  return (
    <>
      <Section title="Built in">
        {data.builtin.map((preset) => (
          <Button
            key={preset}
            selected={data.title === preset}
            onClick={() => act('load', { preset })}
          >
            {preset}
          </Button>
        ))}
      </Section>
      <Section title="Your presets">
        {data.presets.length === 0 && (
          <Box color="label" mb={1}>
            None kept yet.
          </Box>
        )}
        {data.presets.map((preset) => (
          <Box key={preset} mb={0.5}>
            <Button
              selected={data.title === preset}
              onClick={() => act('load', { preset })}
            >
              {preset}
            </Button>
            <Button.Confirm
              icon="trash"
              tooltip="Delete this preset"
              onClick={() => act('delete', { preset })}
            />
          </Box>
        ))}
        <Input
          placeholder="Name for these settings"
          width="200px"
          value={name}
          onChange={setName}
        />
        <Button
          icon="save"
          ml={1}
          disabled={!name}
          onClick={() => {
            act('save', { preset: name });
            setName('');
          }}
        >
          Keep as a preset
        </Button>
      </Section>
    </>
  );
};

const TextPage = () => {
  const { act, data } = useBackend<Data>();
  const [text, setText] = useState('');
  return (
    <>
      <Section title="Paste from world_gen.txt">
        <Box mb={1} color="label">
          Copy one parameter set from Dwarf Fortress&apos;s world_gen.txt and
          paste it here. Settings that change nothing in this game are skipped
          and named.
        </Box>
        <TextArea fluid height="140px" value={text} onChange={setText} />
        <Button
          icon="paste"
          mt={1}
          disabled={!text}
          onClick={() => {
            act('paste', { text });
            setText('');
          }}
        >
          Load these settings
        </Button>
      </Section>
      <Section
        title="Copy to Dwarf Fortress"
        buttons={
          <Button icon="file-export" onClick={() => act('export')}>
            Write out the settings
          </Button>
        }
      >
        {!!data.exported && (
          <TextArea fluid height="180px" value={data.exported} />
        )}
      </Section>
    </>
  );
};

const PAGES: [string, string, () => React.JSX.Element][] = [
  ['basic', 'Basic', BasicPage],
  ['advanced', 'Advanced', AdvancedPage],
  ['presets', 'Presets', PresetPage],
  ['text', 'world_gen.txt', TextPage],
];

const Preview = () => {
  const { act, data } = useBackend<Data>();
  const [view, setView] = useState('biome');
  const { made, map } = data;
  const legends = view === 'legends';
  return (
    <Section
      title={made ? made.name : 'Preview'}
      buttons={
        <>
          <Button
            icon="globe"
            disabled={!!data.busy || !!data.refusal}
            tooltip="Make a world from these settings. Players keep the current one until you use the new one."
            onClick={() => act('make')}
          >
            Make World
          </Button>
          <Button
            icon="check"
            color="good"
            disabled={!made || !!data.busy}
            tooltip="Archive the current world and send new embarks to this one."
            onClick={() => act('use')}
          >
            Use This World
          </Button>
        </>
      }
    >
      {!!data.refusal && (
        <NoticeBox danger>
          These settings can&apos;t make a world: {data.refusal}.
        </NoticeBox>
      )}
      {!!data.busy && (
        <NoticeBox info>{data.stage || 'A world is being made.'}</NoticeBox>
      )}
      {data.report.map((line, i) => (
        <Box key={i} color="label">
          {line}
        </Box>
      ))}
      {!!made && !!map && (
        <>
          <Box my={1}>
            {made.width}x{made.height} tiles, seed {made.seed}, {made.civs}{' '}
            civilizations, {made.sites} sites, {made.years} years of history.
          </Box>
          <LayerButtons layer={view} onLayer={setView} />
          <Button
            mb={1}
            icon="book"
            selected={legends}
            onClick={() => setView('legends')}
          >
            Legends
          </Button>
          {legends ? (
            <Legends world={map} />
          ) : (
            <Box>
              <WorldCanvas world={map} layer={view} />
            </Box>
          )}
        </>
      )}
      {!made && !data.busy && (
        <Box color="label">
          Press Make World to see what these settings give.
        </Box>
      )}
    </Section>
  );
};

export const _WorldDesigner = (props) => {
  const { act, data } = useBackend<Data>();
  const [page, setPage] = useState('basic');
  const Page = PAGES.find(([key]) => key === page)?.[2] || BasicPage;
  return (
    <Window theme="dwarf" width={1120} height={760}>
      <Window.Content scrollable>
        <Stack>
          <Stack.Item width="500px">
            <Section title={`Settings: ${data.title}`}>
              <LabeledList>
                <LabeledList.Item label="World in play">
                  {data.current || 'None'}
                </LabeledList.Item>
                <LabeledList.Item label="Name">
                  <Input
                    placeholder="Random"
                    maxLength={32}
                    value={data.name || ''}
                    onBlur={(name) => act('name', { name })}
                  />
                </LabeledList.Item>
              </LabeledList>
            </Section>
            <Tabs>
              {PAGES.map(([key, label]) => (
                <Tabs.Tab
                  key={key}
                  selected={page === key}
                  onClick={() => setPage(key)}
                >
                  {label}
                </Tabs.Tab>
              ))}
            </Tabs>
            <Page />
          </Stack.Item>
          <Stack.Item grow>
            <Preview />
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
