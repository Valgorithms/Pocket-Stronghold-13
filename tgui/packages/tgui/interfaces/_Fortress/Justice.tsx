import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  NoticeBox,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Nothing, plural, sentence } from '../common/dwarf/parts';
import { DwarfRef } from './types';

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
  suspects: DwarfRef[];
  witnesses: string[];
  date: string;
  closed: boolean;
  cold: boolean;
  outcome: string | null;
  guard: string | null;
  statements: Statement[];
};

type Guard = DwarfRef & {
  cases: {
    id: string;
    crime: string;
    date: string;
    closed: boolean;
    cold: boolean;
  }[];
};

type Data = {
  cases: Case[];
  convicts: { name: string; left: number; chained: boolean }[];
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
  leads: { kind: string; text: string }[];
  statements: Statement[];
  plots: {
    name: string;
    goal: string;
    members: { name: string; alias: string | null }[];
  }[];
};

const NOBODY = 'Nobody';
const UNKNOWN = 'I do not know';

const CaseView = (props: { item: Case }) => {
  const { act, data } = useBackend<Data>();
  const { judge, can_interrogate, crimes, guards = [], dwarf_list = [] } = data;
  const { item } = props;
  const { statements = [] } = item;
  return (
    <Section
      title={`${sentence(item.crime)}, ${item.date}`}
      buttons={
        !!judge &&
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
        {!!item.outcome && (
          <LabeledList.Item label="Outcome">{item.outcome}</LabeledList.Item>
        )}
        {!!item.victim && (
          <LabeledList.Item label="Victim">{item.victim}</LabeledList.Item>
        )}
        {!!item.details && (
          <LabeledList.Item label="Report">{item.details}</LabeledList.Item>
        )}
        <LabeledList.Item label="Witnesses">
          {item.witnesses.join(', ') || 'None'}
        </LabeledList.Item>
        <LabeledList.Item label="Suspects">
          {item.suspects.length === 0 && 'Nobody named'}
          {item.suspects.map((suspect) => (
            <Box key={suspect.key}>
              {suspect.name}{' '}
              {!!judge && !item.closed && (
                <Button.Confirm
                  icon="gavel"
                  tooltip={`${plural(crimes[item.crime], 'minute')} in chains`}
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
        {statements.length > 0 && (
          <LabeledList.Item label="Statements">
            {statements.map((statement, index) => (
              <Box key={index}>
                {statement.text} ({statement.interrogator}, {statement.date})
              </Box>
            ))}
          </LabeledList.Item>
        )}
        {(!item.closed || !!item.guard) && (
          <LabeledList.Item label="Guard">
            {judge && !item.closed ? (
              <Dropdown
                width="14rem"
                selected={item.guard || NOBODY}
                options={[
                  { displayText: NOBODY, value: '' },
                  ...guards.map((guard) => ({
                    displayText: guard.name,
                    value: guard.key,
                  })),
                ]}
                onSelected={(key) =>
                  act('assign_guard', { id: item.id, key: key || null })
                }
              />
            ) : (
              item.guard || NOBODY
            )}
          </LabeledList.Item>
        )}
        {!!can_interrogate && !item.closed && (
          <LabeledList.Item label="Question">
            <Dropdown
              width="14rem"
              placeholder="Pick a dwarf..."
              selected=""
              options={dwarf_list.map((dwarf) => dwarf.name)}
              onSelected={(target) =>
                act('interrogate', { id: item.id, target })
              }
            />
          </LabeledList.Item>
        )}
      </LabeledList>
    </Section>
  );
};

const Cases = () => {
  const { data } = useBackend<Data>();
  const { cases = [], convicts = [] } = data;
  const [which, setWhich] = useState('open');
  const groups: Record<string, { name: string; cases: Case[] }> = {
    open: {
      name: 'Open',
      cases: cases.filter((item) => !item.closed && !item.cold),
    },
    cold: {
      name: 'Over a year old',
      cases: cases.filter((item) => !item.closed && item.cold),
    },
    closed: { name: 'Closed', cases: cases.filter((item) => item.closed) },
  };
  return (
    <>
      {convicts.length > 0 && (
        <Section title="Serving time">
          {convicts.map((convict) => (
            <Line
              key={convict.name}
              icon="link"
              name={
                <>
                  {convict.name}
                  {!convict.chained && <Chip tone="bad">not chained yet</Chip>}
                </>
              }
              text={`${plural(convict.left, 'minute')} left.`}
            />
          ))}
        </Section>
      )}
      <Box className="Choices" mb={1}>
        {Object.keys(groups).map((id) => (
          <Button key={id} selected={which === id} onClick={() => setWhich(id)}>
            {groups[id].name} ({groups[id].cases.length})
          </Button>
        ))}
      </Box>
      {groups[which].cases.length === 0 && (
        <Section>
          <Nothing>No such cases.</Nothing>
        </Section>
      )}
      {groups[which].cases.map((item) => (
        <CaseView key={item.id} item={item} />
      ))}
    </>
  );
};

const Report = (props: { onDone: () => void }) => {
  const { act, data } = useBackend<Data>();
  const { crimes = {}, dwarves = [], max_details } = data;
  const names = Object.keys(crimes);
  const [crime, setCrime] = useState(names[0]);
  const [suspect, setSuspect] = useState(UNKNOWN);
  const [victim, setVictim] = useState('');
  const [details, setDetails] = useState('');
  return (
    <Section title="Report a crime">
      <LabeledList>
        <LabeledList.Item label="Crime">
          <Dropdown
            width="16rem"
            selected={sentence(crime || '')}
            options={names.map((name) => ({
              displayText: sentence(name),
              value: name,
            }))}
            onSelected={setCrime}
          />
        </LabeledList.Item>
        <LabeledList.Item label="Who did it">
          <Dropdown
            width="16rem"
            selected={suspect}
            options={[UNKNOWN, ...dwarves]}
            onSelected={setSuspect}
          />
        </LabeledList.Item>
        <LabeledList.Item label="To whom">
          <Input
            fluid
            value={victim}
            maxLength={63}
            placeholder="Who or what was harmed"
            onChange={setVictim}
          />
        </LabeledList.Item>
        <LabeledList.Item label="What happened">
          <Input
            fluid
            value={details}
            maxLength={max_details}
            placeholder="What you saw"
            onChange={setDetails}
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
          props.onDone();
        }}
      >
        Report it
      </Button>
    </Section>
  );
};

const Guards = () => {
  const { act, data } = useBackend<Data>();
  const { guards = [], judge, dwarf_list = [], restraints = 0 } = data;
  const free = dwarf_list.filter(
    (dwarf) => !guards.some((guard) => guard.key === dwarf.key),
  );
  return (
    <Section
      title="Fortress guard"
      buttons={
        !!judge &&
        free.length > 0 && (
          <Dropdown
            width="14rem"
            placeholder="Appoint a guard..."
            selected=""
            options={free.map((dwarf) => ({
              displayText: dwarf.name,
              value: dwarf.key,
            }))}
            onSelected={(key) => act('add_guard', { key })}
          />
        )
      }
    >
      {guards.length === 0 && <Nothing>The fortress has no guards.</Nothing>}
      {guards.map((guard) => (
        <Line
          key={guard.key}
          icon="user-shield"
          name={guard.name}
          text={
            guard.cases
              .map(
                (held) =>
                  `${sentence(held.crime)}, ${held.date}${held.closed ? ' (closed)' : ''}`,
              )
              .join('; ') || 'No cases.'
          }
          buttons={
            !!judge && (
              <Button
                icon="user-minus"
                onClick={() => act('remove_guard', { key: guard.key })}
              >
                Dismiss
              </Button>
            )
          }
        />
      ))}
      <Box color="label" mt={1}>
        Chains for convicts: {restraints} built, {data.restraints_wanted}{' '}
        wanted.
      </Box>
    </Section>
  );
};

const Leads = () => {
  const { data } = useBackend<Data>();
  const { leads = [], statements = [], plots = [] } = data;
  return (
    <>
      <Section title="Plots">
        {plots.length === 0 && <Nothing>No plots are known.</Nothing>}
        {plots.map((plot) => (
          <Line
            key={plot.name}
            icon="user-secret"
            name={plot.name}
            text={`${plot.goal} In it: ${plot.members
              .map((member) =>
                member.alias ? `${member.alias} (${member.name})` : member.name,
              )
              .join(', ')}`}
          />
        ))}
      </Section>
      <Section title="Leads">
        {leads.length === 0 && <Nothing>Nothing to go on yet.</Nothing>}
        {leads.map((lead, index) => (
          <Line
            key={index}
            icon={lead.kind === 'watch' ? 'eye' : 'comments'}
            name={lead.text}
          />
        ))}
      </Section>
      <Section title="Statements">
        {statements.length === 0 && (
          <Nothing>Nobody has been questioned.</Nothing>
        )}
        {statements.map((statement, index) => (
          <Line
            key={index}
            name={statement.text}
            text={`${statement.speaker}, to ${statement.interrogator}, ${statement.date}`}
          />
        ))}
      </Section>
    </>
  );
};

export const JusticePage = () => {
  const { data } = useBackend<Data>();
  const { cases = [], judge, sheriff } = data;
  const [tab, setTab] = useState('cases');
  const open = cases.filter((item) => !item.closed).length;
  const tabs = [
    { id: 'cases', name: open ? `Cases (${open})` : 'Cases' },
    { id: 'guards', name: 'Guards' },
    { id: 'leads', name: 'Leads' },
    { id: 'report', name: 'Report a crime' },
  ];
  return (
    <>
      <NoticeBox info>
        {sheriff
          ? `${sheriff} is the sheriff and judges the cases.`
          : 'There is no sheriff, so the leader judges the cases.'}
        {!!judge && ' That is you.'}
      </NoticeBox>
      <Tabs>
        {tabs.map((entry) => (
          <Tabs.Tab
            key={entry.id}
            selected={tab === entry.id}
            onClick={() => setTab(entry.id)}
          >
            {entry.name}
          </Tabs.Tab>
        ))}
      </Tabs>
      {tab === 'cases' && <Cases />}
      {tab === 'guards' && <Guards />}
      {tab === 'leads' && <Leads />}
      {tab === 'report' && <Report onDone={() => setTab('cases')} />}
    </>
  );
};
