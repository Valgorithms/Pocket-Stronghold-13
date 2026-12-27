import { useState } from 'react';
import {
  BlockQuote,
  Box,
  Button,
  Dropdown,
  Icon,
  Input,
  LabeledList,
  NoticeBox,
  NumberInput,
  ProgressBar,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type NextTitle = {
  name: string;
  population: number;
  created_wealth: number;
  exported_wealth: number;
};

type Position = {
  key?: string;
  id: string;
  holder: string | null;
  holder_is_npc?: boolean;
  title_needed: string;
  unlocked: boolean;
  appointable?: boolean;
  can_take_over?: boolean;
};

type Mandate = {
  item_name: string;
  made: number;
  needed: number;
  issuer: string;
  time_left: string;
};

type BurrowMember = {
  key: string;
  name: string;
};

type Burrow = {
  id: string;
  name: string;
  description: string;
  color: string;
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  z: number;
  storey: number;
  storey_name: string;
  all_civilians: boolean;
  active: boolean;
  members: BurrowMember[];
};

type DwarfRef = {
  key: string;
  name: string;
  squad: boolean;
  is_npc?: boolean;
};

type ChronicleEntry = {
  time: string;
  text: string;
};

type CurrentPos = {
  x: number;
  y: number;
  z: number;
  storey: number;
};

type FirstStep = {
  id: string;
  title: string;
  tip: string;
  wiki: string;
  done: boolean;
};

type FirstStepsData = {
  steps: FirstStep[];
  done: number;
  total: number;
};

type Data = {
  can_manage: boolean;
  is_leader?: boolean;
  title: string;
  title_rank: number;
  population: number;
  peak_population: number;
  created_wealth: number;
  exported_wealth: number;
  trade_enabled: boolean;
  artifacts: string[];
  next_title: NextTitle | null;
  positions: Position[];
  election_active: boolean;
  mandates: Mandate[];
  civilian_alert_active: boolean;
  active_alert_burrow: string | null;
  max_burrows: number;
  max_side: number;
  current_pos: CurrentPos;
  dwarves: DwarfRef[];
  burrows: Burrow[];
  chronicle: ChronicleEntry[];
  first_steps?: FirstStepsData;
};

const FirstStepsTab = () => {
  const { act, data } = useBackend<Data>();
  const firstSteps = data.first_steps;
  const steps = firstSteps?.steps || [];
  const done = firstSteps?.done || 0;
  const total = firstSteps?.total || steps.length || 6;

  return (
    <Section
      title={`New Fortress Checklist (${done}/${total})`}
      buttons={
        <Button icon="book-open" onClick={() => act('open_wiki', { page: '' })}>
          Open Player Wiki
        </Button>
      }
    >
      <ProgressBar value={done} maxValue={total} color="good" mb={1}>
        {done} of {total} steps complete
      </ProgressBar>
      {done >= total ? (
        <NoticeBox success>
          All six early-fortress milestones are complete! Your stronghold is
          ready to grow.
        </NoticeBox>
      ) : (
        <NoticeBox info>
          Each goal ticks itself off automatically as your dwarves dig, farm,
          brew, build and prepare defences.
        </NoticeBox>
      )}
      <Stack vertical mt={1}>
        {steps.map((step) => (
          <Stack.Item key={step.id}>
            <Stack align="center" mb={0.5}>
              <Stack.Item>
                <Icon
                  name={step.done ? 'check-square' : 'square'}
                  color={step.done ? 'good' : 'label'}
                  mr={1}
                />
              </Stack.Item>
              <Stack.Item grow>
                <Box bold color={step.done ? 'good' : undefined}>
                  {step.title}
                </Box>
                <Box color="label" fontSize="0.9em">
                  {step.tip}
                </Box>
              </Stack.Item>
              <Stack.Item>
                <Button
                  compact
                  icon="external-link-alt"
                  onClick={() => act('open_wiki', { page: step.wiki })}
                >
                  Guide
                </Button>
              </Stack.Item>
            </Stack>
          </Stack.Item>
        ))}
      </Stack>
    </Section>
  );
};

const OverviewTab = () => {
  const { data } = useBackend<Data>();
  const {
    title,
    population,
    peak_population,
    created_wealth,
    exported_wealth,
    trade_enabled,
    next_title,
    artifacts = [],
  } = data;
  return (
    <>
      <Section title="Titles & Wealth">
        <LabeledList>
          <LabeledList.Item label="Title">{title}</LabeledList.Item>
          <LabeledList.Item label="Population">
            {population} living ({peak_population} peak)
          </LabeledList.Item>
          <LabeledList.Item label="Created wealth">
            {created_wealth}
          </LabeledList.Item>
          <LabeledList.Item label="Exported wealth">
            {exported_wealth}
            {!trade_enabled && ' (trade not yet open)'}
          </LabeledList.Item>
        </LabeledList>
      </Section>
      {next_title ? (
        <Section title={`Next Title: ${next_title.name}`}>
          <LabeledList>
            <LabeledList.Item label="Population needed">
              {next_title.population}
            </LabeledList.Item>
            <LabeledList.Item label="Created wealth needed">
              {next_title.created_wealth}
            </LabeledList.Item>
            {!!trade_enabled && (
              <LabeledList.Item label="Exported wealth needed">
                {next_title.exported_wealth}
              </LabeledList.Item>
            )}
          </LabeledList>
        </Section>
      ) : (
        <NoticeBox info>The fortress holds the highest title.</NoticeBox>
      )}
      <Section title={`Artifacts (${artifacts.length})`}>
        {artifacts.length === 0 ? (
          'No artifacts forged yet.'
        ) : (
          <Stack vertical>
            {artifacts.map((entry, idx) => (
              <Stack.Item key={idx}>{entry}</Stack.Item>
            ))}
          </Stack>
        )}
      </Section>
    </>
  );
};

const NoblesTab = () => {
  const { act, data } = useBackend<Data>();
  const {
    is_leader,
    dwarves = [],
    positions = [],
    mandates = [],
    election_active,
  } = data;
  const appointOptions = [
    'Vacant',
    ...dwarves.map((d) => (d.is_npc ? `${d.name} (AI)` : d.name)),
  ];
  return (
    <>
      {!!election_active && (
        <NoticeBox info>A mayor election is currently underway.</NoticeBox>
      )}
      <Section title="Positions">
        <LabeledList>
          {positions.map((pos) => (
            <LabeledList.Item key={pos.id} label={pos.id}>
              <Stack align="center" wrap>
                <Stack.Item grow>
                  {pos.holder
                    ? `${pos.holder}${pos.holder_is_npc ? ' (AI)' : ''}`
                    : pos.unlocked
                      ? 'Vacant'
                      : `Locked (requires ${pos.title_needed})`}
                </Stack.Item>
                {!!pos.can_take_over && !!pos.key && (
                  <Stack.Item>
                    <Button
                      compact
                      icon="user-check"
                      onClick={() =>
                        act('take_over_position', { position: pos.key })
                      }
                    >
                      Take Over
                    </Button>
                  </Stack.Item>
                )}
                {!!is_leader && !!pos.appointable && !!pos.key && (
                  <Stack.Item>
                    <Dropdown
                      placeholder="Appoint..."
                      selected=""
                      options={appointOptions}
                      onSelected={(value) => {
                        if (value === 'Vacant') {
                          act('appoint_position', {
                            position: pos.key,
                            key: '',
                          });
                          return;
                        }
                        const picked = dwarves.find(
                          (d) =>
                            (d.is_npc ? `${d.name} (AI)` : d.name) === value,
                        );
                        if (picked) {
                          act('appoint_position', {
                            position: pos.key,
                            key: picked.key,
                          });
                        }
                      }}
                    />
                  </Stack.Item>
                )}
              </Stack>
            </LabeledList.Item>
          ))}
        </LabeledList>
      </Section>
      <Section title={`Active Mandates (${mandates.length})`}>
        {mandates.length === 0 ? (
          'No active mandates.'
        ) : (
          <Stack vertical>
            {mandates.map((mandate, idx) => (
              <Stack.Item key={idx}>
                {mandate.issuer}: make {mandate.needed} {mandate.item_name} (
                {mandate.made}/{mandate.needed}, {mandate.time_left} left)
              </Stack.Item>
            ))}
          </Stack>
        )}
      </Section>
    </>
  );
};

const BurrowsTab = () => {
  const { act, data } = useBackend<Data>();
  const {
    can_manage,
    civilian_alert_active,
    active_alert_burrow,
    max_burrows,
    max_side,
    current_pos,
    dwarves = [],
    burrows = [],
  } = data;
  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [color, setColor] = useState('#5ea3e8');
  const [width, setWidth] = useState(5);
  const [height, setHeight] = useState(5);
  const [allCiv, setAllCiv] = useState(true);
  const activeBurrow = burrows.find((b) => b.id === active_alert_burrow);

  return (
    <>
      {civilian_alert_active ? (
        <NoticeBox danger>
          <Stack align="center">
            <Stack.Item grow>
              CIVILIAN ALERT ACTIVE: civilians are retreating to{' '}
              {activeBurrow ? activeBurrow.name : 'burrow'}.
            </Stack.Item>
            {!!can_manage && (
              <Stack.Item>
                <Button
                  icon="bell-slash"
                  onClick={() => act('deactivate_alert')}
                >
                  Lift Alert
                </Button>
              </Stack.Item>
            )}
          </Stack>
        </NoticeBox>
      ) : (
        <NoticeBox info>No civilian alert active.</NoticeBox>
      )}

      {!!can_manage && (
        <Section title={`Create Burrow (${burrows.length}/${max_burrows})`}>
          <LabeledList>
            <LabeledList.Item label="Name">
              <Input
                fluid
                value={name}
                maxLength={32}
                placeholder="Safe Hall"
                onChange={(value) => setName(value)}
              />
            </LabeledList.Item>
            <LabeledList.Item label="Description">
              <Input
                fluid
                value={description}
                maxLength={120}
                placeholder="Underground shelter for civilians"
                onChange={(value) => setDescription(value)}
              />
            </LabeledList.Item>
            <LabeledList.Item label="Color">
              <Input
                width="8rem"
                value={color}
                maxLength={7}
                placeholder="#5ea3e8"
                onChange={(value) => setColor(value)}
              />
            </LabeledList.Item>
            <LabeledList.Item label="Size (from your tile)">
              <Stack align="center">
                <Stack.Item>
                  W:{' '}
                  <NumberInput
                    value={width}
                    minValue={1}
                    maxValue={max_side}
                    onChange={setWidth}
                  />
                </Stack.Item>
                <Stack.Item>
                  H:{' '}
                  <NumberInput
                    value={height}
                    minValue={1}
                    maxValue={max_side}
                    onChange={setHeight}
                  />
                </Stack.Item>
                <Stack.Item color="label">
                  ({current_pos.x},{current_pos.y},z{current_pos.z},s
                  {current_pos.storey})
                </Stack.Item>
              </Stack>
            </LabeledList.Item>
          </LabeledList>
          <Stack mt={1} align="center">
            <Stack.Item>
              <Button.Checkbox
                checked={allCiv}
                onClick={() => setAllCiv(!allCiv)}
              >
                All civilians
              </Button.Checkbox>
            </Stack.Item>
            <Stack.Item grow />
            <Stack.Item>
              <Button
                icon="plus"
                disabled={!name.trim() || burrows.length >= max_burrows}
                onClick={() => {
                  act('create_burrow', {
                    name: name.trim(),
                    description: description.trim(),
                    color,
                    x1: current_pos.x,
                    y1: current_pos.y,
                    x2: current_pos.x + width - 1,
                    y2: current_pos.y + height - 1,
                    z: current_pos.z,
                    storey: current_pos.storey,
                    all_civilians: allCiv,
                  });
                  setName('');
                  setDescription('');
                }}
              >
                Create Burrow
              </Button>
            </Stack.Item>
          </Stack>
        </Section>
      )}

      {burrows.length === 0 ? (
        <NoticeBox>No burrows designated yet.</NoticeBox>
      ) : (
        burrows.map((burrow) => {
          const isAlert =
            civilian_alert_active && active_alert_burrow === burrow.id;
          const freeDwarves = dwarves.filter(
            (d) => !burrow.members.some((m) => m.key === d.key),
          );
          return (
            <Section
              key={burrow.id}
              title={burrow.name}
              buttons={
                !!can_manage && (
                  <>
                    <Button
                      icon="bell"
                      color={isAlert ? 'bad' : undefined}
                      onClick={() =>
                        act(isAlert ? 'deactivate_alert' : 'set_alert', {
                          active: !isAlert,
                          id: burrow.id,
                        })
                      }
                    >
                      {isAlert ? 'Lift Alert' : 'Sound Alert'}
                    </Button>
                    <Button.Confirm
                      icon="trash"
                      onClick={() => act('delete_burrow', { id: burrow.id })}
                    >
                      Delete
                    </Button.Confirm>
                  </>
                )
              }
            >
              <LabeledList>
                {!!burrow.description && (
                  <LabeledList.Item label="Description">
                    {burrow.description}
                  </LabeledList.Item>
                )}
                <LabeledList.Item label="Bounds">
                  ({burrow.x1},{burrow.y1}) to ({burrow.x2},{burrow.y2}) on{' '}
                  {burrow.storey_name}
                </LabeledList.Item>
                <LabeledList.Item label="Civilians">
                  <Button.Checkbox
                    disabled={!can_manage}
                    checked={burrow.all_civilians}
                    onClick={() =>
                      act('toggle_burrow_civilians', {
                        id: burrow.id,
                        enabled: !burrow.all_civilians,
                      })
                    }
                  >
                    All non-squad civilians
                  </Button.Checkbox>
                </LabeledList.Item>
                <LabeledList.Item label={`Members (${burrow.members.length})`}>
                  {burrow.members.length === 0 && 'None explicitly assigned'}
                  {burrow.members.map((member) => (
                    <Box key={member.key}>
                      {member.name}{' '}
                      {!!can_manage && (
                        <Button
                          compact
                          icon="times"
                          onClick={() =>
                            act('assign_burrow', {
                              id: burrow.id,
                              key: member.key,
                              assigned: false,
                            })
                          }
                        />
                      )}
                    </Box>
                  ))}
                  {!!can_manage && freeDwarves.length > 0 && (
                    <Box mt={0.5}>
                      <Dropdown
                        placeholder="Assign a dwarf..."
                        selected=""
                        options={freeDwarves.map((d) => d.name)}
                        onSelected={(value) => {
                          const target = freeDwarves.find(
                            (d) => d.name === value,
                          );
                          if (target) {
                            act('assign_burrow', {
                              id: burrow.id,
                              key: target.key,
                              assigned: true,
                            });
                          }
                        }}
                      />
                    </Box>
                  )}
                </LabeledList.Item>
              </LabeledList>
            </Section>
          );
        })
      )}
    </>
  );
};

const ChronicleTab = () => {
  const { data } = useBackend<Data>();
  const { chronicle = [] } = data;
  if (chronicle.length === 0) {
    return <NoticeBox>Nothing has been written down yet.</NoticeBox>;
  }
  return (
    <Section title="Recent Chronicle">
      {[...chronicle].reverse().map((entry, idx) => (
        <BlockQuote key={idx} mb={0.5}>
          <Box inline color="label" mr={1}>
            {entry.time}
          </Box>
          {entry.text}
        </BlockQuote>
      ))}
    </Section>
  );
};

export const _FortressOverview = () => {
  const { act, data } = useBackend<Data>();
  const { title, title_rank, population, can_manage, first_steps } = data;
  const showFirstStepsDefault =
    !!first_steps &&
    (title_rank || 1) <= 1 &&
    first_steps.done < first_steps.total;
  const [tab, setTab] = useState<
    'first_steps' | 'overview' | 'nobles' | 'burrows' | 'chronicle'
  >(showFirstStepsDefault ? 'first_steps' : 'overview');

  return (
    <Window theme="dwarf" width={620} height={640}>
      <Window.Content scrollable>
        <Stack align="center" mb={1}>
          <Stack.Item grow textAlign="center">
            {title} — {population} living dwarves
          </Stack.Item>
          <Stack.Item>
            <Button
              compact
              icon="book-open"
              onClick={() => act('open_wiki', { page: '' })}
            >
              Wiki
            </Button>
          </Stack.Item>
        </Stack>
        {!can_manage && (
          <NoticeBox info>
            View only. Only the fortress leader or manager can edit burrows or
            alerts.
          </NoticeBox>
        )}
        <Tabs>
          <Tabs.Tab
            selected={tab === 'first_steps'}
            onClick={() => setTab('first_steps')}
          >
            First Steps
            {first_steps ? ` (${first_steps.done}/${first_steps.total})` : ''}
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'overview'}
            onClick={() => setTab('overview')}
          >
            Titles & Wealth
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'nobles'}
            onClick={() => setTab('nobles')}
          >
            Nobles & Mandates
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'burrows'}
            onClick={() => setTab('burrows')}
          >
            Burrows & Alert
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'chronicle'}
            onClick={() => setTab('chronicle')}
          >
            Chronicle
          </Tabs.Tab>
        </Tabs>
        {tab === 'first_steps' && <FirstStepsTab />}
        {tab === 'overview' && <OverviewTab />}
        {tab === 'nobles' && <NoblesTab />}
        {tab === 'burrows' && <BurrowsTab />}
        {tab === 'chronicle' && <ChronicleTab />}
      </Window.Content>
    </Window>
  );
};
