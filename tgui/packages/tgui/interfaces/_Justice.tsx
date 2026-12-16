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
};

type Convict = {
  name: string;
  left: number;
  chained: boolean;
};

type Data = {
  cases: Case[];
  convicts: Convict[];
  judge: boolean;
  sheriff: string | null;
  crimes: Record<string, number>;
  dwarves: string[];
  max_details: number;
};

const UNKNOWN = 'Unknown';

const CaseView = (props: { item: Case }) => {
  const { act, data } = useBackend<Data>();
  const { judge, crimes } = data;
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
              {judge && !item.closed && (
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
        {!!item.outcome && (
          <LabeledList.Item label="Outcome">{item.outcome}</LabeledList.Item>
        )}
      </LabeledList>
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
            onInput={(e, value) => setVictim(value)}
          />
        </LabeledList.Item>
        <LabeledList.Item label="What happened">
          <Input
            fluid
            value={details}
            maxLength={max_details}
            placeholder="What you saw"
            onInput={(e, value) => setDetails(value)}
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

export const _Justice = () => {
  const { data } = useBackend<Data>();
  const { cases = [], convicts = [], judge, sheriff } = data;
  const [tab, setTab] = useState('open');
  const open = cases.filter((item) => !item.closed);
  const closed = cases.filter((item) => item.closed);
  return (
    <Window width={520} height={620}>
      <Window.Content scrollable>
        <NoticeBox info>
          {sheriff
            ? `${sheriff} is the sheriff and judges the fortress's cases.`
            : 'The fortress has no sheriff, so its leader judges the cases.'}
          {judge && ' You judge them.'}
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
          <Tabs.Tab
            selected={tab === 'convicts'}
            onClick={() => setTab('convicts')}
          >
            Convicts ({convicts.length})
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
        {tab === 'report' && <Report />}
      </Window.Content>
    </Window>
  );
};
