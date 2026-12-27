import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Suspect = {
  key: string;
  name: string;
};

type Statement = {
  speaker: string;
  text: string;
  date: string;
  interrogator: string;
};

type Case = {
  id: string;
  crime: string;
  details: string;
  victim: string;
  suspects: Suspect[];
  witnesses: string[];
  date: string;
  closed: boolean;
  cold: boolean;
  outcome: string | null;
  guard: string | null;
  statements: Statement[];
};

type Convict = {
  name: string;
  left: number;
  chained: boolean;
};

type GuardCase = {
  id: string;
  crime: string;
  date: string;
  closed: boolean;
  cold: boolean;
};

type Guard = {
  key: string;
  name: string;
  cases: GuardCase[];
};

type DwarfRef = {
  key: string;
  name: string;
};

type Lead = {
  kind: string;
  name: string;
  text: string;
  case_id: string | null;
  date: string;
};

type PlotMember = {
  name: string;
  alias: string | null;
};

type Plot = {
  name: string;
  goal: string;
  members: PlotMember[];
};

type Data = {
  cases: Case[];
  convicts: Convict[];
  judge: boolean;
  can_interrogate: boolean;
  sheriff: string | null;
  crimes: Record<string, number>;
  dwarves: string[];
  dwarf_list: DwarfRef[];
  max_details: number;
  guards: Guard[];
  restraints: number;
  restraints_wanted: number;
  leads: Lead[];
  statements: Statement[];
  plots: Plot[];
};

const UNKNOWN = 'Unknown';
const NO_GUARD = 'Nobody';

const Interrogate = (props: { id: string }) => {
  const { act, data } = useBackend<Data>();
  const { dwarf_list = [] } = data;
  const [target, setTarget] = useState('');
  const names = dwarf_list.map((dwarf) => dwarf.name);
  return (
    <Stack mt={1}>
      <Stack.Item grow>
        <Dropdown
          fluid
          placeholder="Question whom?"
          selected={target}
          options={names}
          onSelected={(value) => setTarget(value)}
        />
      </Stack.Item>
      <Stack.Item>
        <Button
          icon="comments"
          disabled={!target}
          onClick={() => act('interrogate', { id: props.id, target })}
        >
          Interrogate
        </Button>
      </Stack.Item>
    </Stack>
  );
};

const CaseView = (props: { item: Case }) => {
  const { act, data } = useBackend<Data>();
  const { judge, can_interrogate, crimes, guards = [] } = data;
  const { item } = props;
  return (
    <Section
      title={`${item.crime} (${item.date})${item.cold ? ', cold case' : ''}`}
      buttons={
        judge &&
        !item.closed && (
          <Button.Confirm
            icon="times"
            onClick={() => act('dismiss', { id: item.id })}
          >
            Dismiss
          </Button.Confirm>
        )
      }
    >
      <LabeledList>
        {!!item.victim && (
          <LabeledList.Item label="Victim">{item.victim}</LabeledList.Item>
        )}
        {!!item.details && (
          <LabeledList.Item label="Report">{item.details}</LabeledList.Item>
        )}
        <LabeledList.Item label="Witnesses">
          {item.witnesses.length ? item.witnesses.join(', ') : 'None'}
        </LabeledList.Item>
        <LabeledList.Item label="Suspects">
          {item.suspects.length === 0 && 'Nobody named'}
          {item.suspects.map((suspect) => (
            <Box key={suspect.key}>
              {suspect.name}{' '}
              {!!judge && !item.closed && (
                <Button.Confirm
                  icon="gavel"
                  tooltip={`Sentence: ${crimes[item.crime]} minutes in chains.`}
                  onClick={() =>
                    act('convict', { id: item.id, key: suspect.key })
                  }
                >
                  Convict
                </Button.Confirm>
              )}
            </Box>
          ))}
        </LabeledList.Item>
        <LabeledList.Item label="Guard">
          {item.guard || 'None'}
          {!!judge && (
            <Box mt={1}>
              <Dropdown
                selected={item.guard || NO_GUARD}
                options={[NO_GUARD, ...guards.map((guard) => guard.name)]}
                onSelected={(value) => {
                  const guard = guards.find((entry) => entry.name === value);
                  act('assign_guard', {
                    id: item.id,
                    key: guard ? guard.key : null,
                  });
                }}
              />
            </Box>
          )}
        </LabeledList.Item>
        <LabeledList.Item label="Statements">
          {(!item.statements || item.statements.length === 0) &&
            'Nothing said yet'}
          {(item.statements || []).map((statement, index) => (
            <Box key={index}>
              {statement.text} ({statement.interrogator}, {statement.date})
            </Box>
          ))}
        </LabeledList.Item>
        {!!item.outcome && (
          <LabeledList.Item label="Outcome">{item.outcome}</LabeledList.Item>
        )}
      </LabeledList>
      {!!can_interrogate && !item.closed && (
        <Interrogate id={item.id} />
      )}
    </Section>
  );
};

const Report = () => {
  const { act, data } = useBackend<Data>();
  const { crimes, dwarves, max_details } = data;
  const crimeNames = Object.keys(crimes);
  const [crime, setCrime] = useState(crimeNames[0]);
  const [suspect, setSuspect] = useState(UNKNOWN);
  const [victim, setVictim] = useState('');
  const [details, setDetails] = useState('');
  return (
    <Section title="Report a crime">
      <LabeledList>
        <LabeledList.Item label="Crime">
          <Dropdown
            selected={crime}
            options={crimeNames}
            onSelected={(value) => setCrime(value)}
          />
        </LabeledList.Item>
        <LabeledList.Item label="Who did it">
          <Dropdown
            selected={suspect}
            options={[UNKNOWN, ...dwarves]}
            onSelected={(value) => setSuspect(value)}
          />
        </LabeledList.Item>
        <LabeledList.Item label="Against whom">
          <Input
            fluid
            value={victim}
            maxLength={63}
            placeholder="Who or what was harmed"
            onChange={(value) => setVictim(value)}
          />
        </LabeledList.Item>
        <LabeledList.Item label="What happened">
          <Input
            fluid
            value={details}
            maxLength={max_details}
            placeholder="What you saw"
            onChange={(value) => setDetails(value)}
          />
        </LabeledList.Item>
      </LabeledList>
      <Button
        mt={1}
        icon="bullhorn"
        onClick={() => {
          act('report', {
            crime,
            suspect: suspect === UNKNOWN ? null : suspect,
            victim,
            details,
          });
          setVictim('');
          setDetails('');
        }}
      >
        Report
      </Button>
    </Section>
  );
};

const Guards = () => {
  const { act, data } = useBackend<Data>();
  const { guards = [], judge, dwarf_list = [], restraints, restraints_wanted } =
    data;
  const [pick, setPick] = useState('');
  const free = dwarf_list.filter(
    (dwarf) => !guards.some((guard) => guard.key === dwarf.key),
  );
  return (
    <>
      <NoticeBox info>
        {restraints} restraint{restraints === 1 ? '' : 's'} built,{' '}
        {restraints_wanted} wanted for the fortress.
      </NoticeBox>
      {!!judge && (
        <Section title="Appoint a guard">
          <Stack>
            <Stack.Item grow>
              <Dropdown
                fluid
                placeholder="Pick a dwarf..."
                selected={pick}
                options={free.map((dwarf) => dwarf.name)}
                onSelected={(value) => setPick(value)}
              />
            </Stack.Item>
            <Stack.Item>
              <Button
                icon="user-plus"
                disabled={!pick}
                onClick={() => {
                  const dwarf = free.find((entry) => entry.name === pick);
                  if (dwarf) {
                    act('add_guard', { key: dwarf.key });
                    setPick('');
                  }
                }}
              >
                Appoint
              </Button>
            </Stack.Item>
          </Stack>
        </Section>
      )}
      {guards.length === 0 && (
        <NoticeBox>The fortress has no guards.</NoticeBox>
      )}
      {guards.map((guard) => (
        <Section
          key={guard.key}
          title={`${guard.name} (${guard.cases.length} case${
            guard.cases.length === 1 ? '' : 's'
          })`}
          buttons={
            !!judge && (
              <Button
                icon="user-minus"
                onClick={() => act('remove_guard', { key: guard.key })}
              >
                Remove
              </Button>
            )
          }
        >
          {guard.cases.length === 0 && 'No cases.'}
          <Stack vertical>
            {guard.cases.map((held) => (
              <Stack.Item key={held.id}>
                {held.crime} ({held.date})
                {held.closed ? ', closed' : held.cold ? ', cold' : ''}
              </Stack.Item>
            ))}
          </Stack>
        </Section>
      ))}
    </>
  );
};

const Intelligence = () => {
  const { data } = useBackend<Data>();
  const { leads = [], statements = [], plots = [] } = data;
  return (
    <>
      <Section title="Plots">
        {plots.length === 0 && 'No plots known.'}
        {plots.map((plot) => (
          <Box key={plot.name} mb={1}>
            <Box bold>{plot.name}</Box>
            <Box>{plot.goal}</Box>
            <Box>
              Members:{' '}
              {plot.members
                .map((member) =>
                  member.alias
                    ? `${member.alias} (${member.name})`
                    : member.name,
                )
                .join(', ')}
            </Box>
          </Box>
        ))}
      </Section>
      <Section title="Leads">
        {leads.length === 0 && 'Nothing to go on yet.'}
        <Stack vertical>
          {leads.map((lead, index) => (
            <Stack.Item key={index}>
              {lead.kind === 'watch' ? 'Watch' : 'Question'}: {lead.text}
            </Stack.Item>
          ))}
        </Stack>
      </Section>
      <Section title="Statements">
        {statements.length === 0 && 'Nobody has been questioned.'}
        <Stack vertical>
          {statements.map((statement, index) => (
            <Stack.Item key={index}>
              {statement.speaker} ({statement.interrogator},{' '}
              {statement.date}): {statement.text}
            </Stack.Item>
          ))}
        </Stack>
      </Section>
    </>
  );
};

export const _Justice = () => {
  const { data } = useBackend<Data>();
  const { cases = [], convicts = [], judge, sheriff } = data;
  const [tab, setTab] = useState('open');
  const open = cases.filter((item) => !item.closed && !item.cold);
  const closed = cases.filter((item) => item.closed);
  const cold = cases.filter((item) => !item.closed && item.cold);
  return (
    <Window width={560} height={660}>
      <Window.Content scrollable>
        <NoticeBox info>
          {sheriff
            ? `${sheriff} is the sheriff and judges the fortress's cases.`
            : 'The fortress has no sheriff, so its leader judges the cases.'}
          {!!judge && ' You judge them.'}
        </NoticeBox>
        <Tabs>
          <Tabs.Tab selected={tab === 'open'} onClick={() => setTab('open')}>
            Open cases ({open.length})
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'closed'}
            onClick={() => setTab('closed')}
          >
            Closed cases
          </Tabs.Tab>
          <Tabs.Tab selected={tab === 'cold'} onClick={() => setTab('cold')}>
            Cold cases ({cold.length})
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'guards'}
            onClick={() => setTab('guards')}
          >
            Fortress guard
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'convicts'}
            onClick={() => setTab('convicts')}
          >
            Convicts ({convicts.length})
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'intelligence'}
            onClick={() => setTab('intelligence')}
          >
            Intelligence
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'report'}
            onClick={() => setTab('report')}
          >
            Report a crime
          </Tabs.Tab>
        </Tabs>
        {tab === 'open' &&
          (open.length ? (
            open.map((item) => <CaseView key={item.id} item={item} />)
          ) : (
            <NoticeBox>No open cases.</NoticeBox>
          ))}
        {tab === 'closed' &&
          (closed.length ? (
            closed.map((item) => <CaseView key={item.id} item={item} />)
          ) : (
            <NoticeBox>No closed cases.</NoticeBox>
          ))}
        {tab === 'cold' &&
          (cold.length ? (
            cold.map((item) => <CaseView key={item.id} item={item} />)
          ) : (
            <NoticeBox>No cold cases.</NoticeBox>
          ))}
        {tab === 'guards' && <Guards />}
        {tab === 'convicts' && (
          <Section>
            {convicts.length === 0 && 'Nobody has time to serve.'}
            <Stack vertical>
              {convicts.map((convict) => (
                <Stack.Item key={convict.name}>
                  {convict.name}: {convict.left} minutes left,{' '}
                  {convict.chained ? 'in chains' : 'not yet chained'}
                </Stack.Item>
              ))}
            </Stack>
          </Section>
        )}
        {tab === 'intelligence' && <Intelligence />}
        {tab === 'report' && <Report />}
      </Window.Content>
    </Window>
  );
};
