import { useState } from 'react';
import {
  Box,
  Button,
  Input,
  LabeledList,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Nothing, plural } from '../common/dwarf/parts';
import { FortressButton, FortressLine, rowText } from './FortressLine';
import { Account, FortressRow } from './types';

type Member = Account & {
  you: boolean;
  leader: boolean;
  online: boolean;
  days: number | null;
  visits: number;
  works: boolean;
};

type Dated = Account & { when: string | null };

type Roster = {
  manage: boolean;
  admin: boolean;
  allow_private: boolean;
  away_days: number;
  status: 'queued' | 'loading' | 'running' | 'parked';
  stopping: boolean;
  updating: boolean;
  open_to_all: boolean;
  leader_only: boolean;
  ai_work: boolean;
  members: Member[];
  invited: Dated[];
  requests: Dated[];
  banned: Dated[];
};

type FortressPage = FortressRow & {
  chronicle: { time: string; text: string }[];
  roster?: Roster;
};

type Data = {
  fortresses?: FortressRow[];
  fortress: FortressPage | null;
};

const SHOWN: [string, string, (row: FortressRow) => boolean][] = [
  ['all', 'All', () => true],
  ['yours', 'Yours', (row) => row.member],
  ['open', 'Open to you', (row) => row.action === 'go'],
  ['fallen', 'Fallen', (row) => row.fallen],
  ['adventures', 'Adventures', (row) => !!row.place],
];

const FortressList = (props: { rows: FortressRow[] }) => {
  const [shown, setShown] = useState('all');
  const [search, setSearch] = useState('');
  const { rows } = props;
  const wanted = SHOWN.find(([id]) => id === shown)?.[2] || (() => true);
  const words = search.toLowerCase();
  const found = rows.filter(
    (row) =>
      wanted(row) && `${row.name} ${row.owner}`.toLowerCase().includes(words),
  );
  return (
    <>
      <Box className="Form" mb={1}>
        <Box className="Choices">
          {SHOWN.map(([id, name, test]) => (
            <Button
              key={id}
              selected={shown === id}
              onClick={() => setShown(id)}
            >
              {name} {rows.filter(test).length}
            </Button>
          ))}
        </Box>
        <Box className="Form__grow">
          <Input
            fluid
            placeholder="Find by name or leader"
            value={search}
            onChange={setSearch}
          />
        </Box>
      </Box>
      <Section>
        {found.length === 0 && (
          <Nothing>
            {rows.length
              ? 'No fortress here is like that.'
              : 'No fortress has been founded yet. Pick a site on the World page to found the first.'}
          </Nothing>
        )}
        {found.map((row) => (
          <FortressLine key={row.id} row={row} />
        ))}
      </Section>
    </>
  );
};

const seen = (member: Member) => {
  if (member.online) {
    return 'here now';
  }
  if (member.days === null) {
    return 'never seen';
  }
  if (member.days === 0) {
    return 'seen today';
  }
  return `seen ${plural(member.days, 'day')} ago`;
};

const MemberLine = (props: {
  id: string;
  roster: Roster;
  member: Member;
  adventure: boolean;
}) => {
  const { act } = useBackend();
  const { id, roster, member, adventure } = props;
  const params = { id, key: member.key };
  return (
    <Line
      icon={member.leader ? 'crown' : 'user'}
      name={
        <>
          {member.name}
          {!!member.you && <Chip tone="quiet">you</Chip>}
          {!!member.leader && <Chip>leads</Chip>}
        </>
      }
      text={`${seen(member)}, ${plural(member.visits, 'visit')}`}
      buttons={
        <>
          {!adventure && !!(roster.manage || member.you) && (
            <Button
              icon={member.works ? 'hammer' : 'bed'}
              tooltip="What this player's dwarf does while they are away"
              onClick={() =>
                act('dwarf_works', { ...params, value: !member.works })
              }
            >
              {member.works ? 'Dwarf works' : 'Dwarf sleeps'}
            </Button>
          )}
          {!!roster.manage && !member.leader && (
            <>
              <Button.Confirm
                icon="crown"
                tooltip="Hand over the lead"
                onClick={() => act('lead', params)}
              />
              <Button.Confirm
                icon="user-minus"
                tooltip="Take them off the list"
                onClick={() => act('remove', params)}
              />
              <Button.Confirm
                icon="ban"
                tooltip="Ban them"
                onClick={() => act('ban', params)}
              />
            </>
          )}
        </>
      }
    />
  );
};

const InviteForm = (props: { id: string }) => {
  const { act } = useBackend();
  const [key, setKey] = useState('');
  const invite = () => {
    if (key.trim()) {
      act('invite', { id: props.id, key: key.trim() });
      setKey('');
    }
  };
  return (
    <Box className="Form Fold">
      <Box className="Form__grow">
        <Input
          fluid
          maxLength={32}
          placeholder="A player's BYOND key, or d: and their Discord id"
          value={key}
          onChange={setKey}
          onEnter={invite}
        />
      </Box>
      <Button icon="user-plus" disabled={!key.trim()} onClick={invite}>
        Invite
      </Button>
    </Box>
  );
};

const PlayersTab = (props: { fortress: FortressPage; roster: Roster }) => {
  const { act } = useBackend();
  const { fortress, roster } = props;
  const { id } = fortress;
  return (
    <>
      {!!roster.manage && roster.requests.length > 0 && (
        <Section title="Asking to join">
          {roster.requests.map(({ key, name, when }) => (
            <Line
              key={key}
              icon="hand-paper"
              name={name}
              text={when}
              buttons={
                <>
                  <Button
                    icon="check"
                    color="good"
                    onClick={() => act('approve', { id, key })}
                  >
                    Let in
                  </Button>
                  <Button
                    icon="times"
                    onClick={() => act('reject', { id, key })}
                  >
                    Turn away
                  </Button>
                </>
              }
            />
          ))}
        </Section>
      )}
      <Section title="Who belongs to it">
        {roster.members.map((member) => (
          <MemberLine
            key={member.key}
            id={id}
            roster={roster}
            member={member}
            adventure={!!fortress.place}
          />
        ))}
        {roster.invited.map(({ key, name }) => (
          <Line
            key={key}
            icon="envelope"
            name={
              <>
                {name}
                <Chip tone="quiet">invited</Chip>
              </>
            }
            buttons={
              !!roster.manage && (
                <>
                  <Button.Confirm
                    icon="user-minus"
                    tooltip="Take back the invite"
                    onClick={() => act('remove', { id, key })}
                  />
                  <Button.Confirm
                    icon="ban"
                    tooltip="Ban them"
                    onClick={() => act('ban', { id, key })}
                  />
                </>
              )
            }
          />
        ))}
        {!!roster.manage && <InviteForm id={id} />}
        <Box mt={1} color="label">
          When the leader stays away for {plural(roster.away_days, 'day')}, the
          member who came most often takes the lead.
        </Box>
      </Section>
      {!!roster.manage && roster.banned.length > 0 && (
        <Section title="Banned">
          {roster.banned.map(({ key, name, when }) => (
            <Line
              key={key}
              icon="ban"
              name={name}
              text={when}
              buttons={
                <Button icon="undo" onClick={() => act('unban', { id, key })}>
                  Lift the ban
                </Button>
              }
            />
          ))}
        </Section>
      )}
    </>
  );
};

/** Two answers to one question, the one that holds picked out. */
const Either = (props: {
  value: boolean;
  yes: string;
  no: string;
  onPick: (value: boolean) => void;
}) => (
  <Box className="Choices">
    <Button selected={props.value} onClick={() => props.onPick(true)}>
      {props.yes}
    </Button>
    <Button selected={!props.value} onClick={() => props.onPick(false)}>
      {props.no}
    </Button>
  </Box>
);

// Why an admin can't do these now, or null.

const stopRefusal = (roster: Roster) => {
  if (roster.stopping) {
    return 'It is already shutting down.';
  }
  if (roster.status === 'parked') {
    return 'It is already asleep.';
  }
  if (roster.status === 'loading') {
    return 'It is still starting up. Shut it down once it is running.';
  }
  return null;
};

const updateRefusal = (roster: Roster) => {
  if (roster.stopping) {
    return 'It is shutting down, and starts on the latest build when woken.';
  }
  if (roster.updating) {
    return 'It is already updating.';
  }
  if (roster.status === 'loading') {
    return 'It is starting up, on the latest build already.';
  }
  if (roster.status === 'queued') {
    return 'It starts on the latest build when it gets a slot.';
  }
  return null;
};

const deleteRefusal = (roster: Roster) =>
  roster.status === 'running' || roster.status === 'loading'
    ? 'Shut it down first. It can be deleted once it is asleep.'
    : null;

const AdminSection = (props: { id: string; roster: Roster }) => {
  const { act } = useBackend();
  const { id, roster } = props;
  return (
    <Section title="Admin">
      <Line
        icon="power-off"
        name="Shut it down"
        text={
          stopRefusal(roster) ||
          (roster.status === 'queued'
            ? 'Takes it out of the line for a slot. It sleeps until a member wakes it.'
            : 'Warns its players for ten seconds, saves it and sends them back here. A member can wake it again.')
        }
        buttons={
          <Button.Confirm
            disabled={!!stopRefusal(roster)}
            onClick={() => act('shut_down', { id })}
          >
            Shut down
          </Button.Confirm>
        }
      />
      <Line
        icon="sync-alt"
        name="Update it"
        text={
          updateRefusal(roster) ||
          (roster.status === 'parked'
            ? 'Starts it on the latest build when there is room, saves it and lets it sleep again.'
            : "Builds the latest version first. Then its players get the host's countdown, and it is saved and started again.")
        }
        buttons={
          <Button.Confirm
            disabled={!!updateRefusal(roster)}
            onClick={() => act('update', { id })}
          >
            Update
          </Button.Confirm>
        }
      />
      <Line
        icon="trash"
        name="Delete it"
        text={
          deleteRefusal(roster) ||
          "Erases its world, its chronicle and its list of players for good. This can't be undone."
        }
        buttons={
          <Button.Confirm
            color="bad"
            confirmContent="Delete for good?"
            disabled={!!deleteRefusal(roster)}
            onClick={() => act('delete', { id })}
          >
            Delete
          </Button.Confirm>
        }
      />
    </Section>
  );
};

const SettingsTab = (props: { fortress: FortressPage; roster: Roster }) => {
  const { act } = useBackend();
  const { fortress, roster } = props;
  const { id } = fortress;
  const set = (action: string) => (value: boolean) =>
    act(action, { id, value });
  return (
    <>
      {!!roster.manage && (
        <Section title="Settings">
          <LabeledList>
            {!!roster.allow_private && (
              <LabeledList.Item label="Who may join">
                <Either
                  value={roster.open_to_all}
                  yes="Anyone"
                  no="Only players you approve"
                  onPick={set('public')}
                />
              </LabeledList.Item>
            )}
            <LabeledList.Item label="Who may wake it">
              <Either
                value={!roster.leader_only}
                yes="Any member"
                no="Members while the leader is online"
                onPick={(value) => set('leader_only')(!value)}
              />
            </LabeledList.Item>
            {!fortress.place && (
              <LabeledList.Item label="Dwarves nobody plays">
                <Either
                  value={roster.ai_work}
                  yes="Work on their own"
                  no="Sleep until somebody claims them"
                  onPick={set('ai_work')}
                />
              </LabeledList.Item>
            )}
          </LabeledList>
        </Section>
      )}
      {!!roster.admin && <AdminSection id={id} roster={roster} />}
    </>
  );
};

const FortressDetail = (props: { fortress: FortressPage }) => {
  const { act } = useBackend();
  const [tab, setTab] = useState('players');
  const { fortress } = props;
  const { roster, chronicle } = fortress;
  const shown = roster ? tab : 'chronicle';
  return (
    <>
      <Box className="Form" mb={1}>
        <Button icon="arrow-left" onClick={() => act('select', { id: null })}>
          All fortresses
        </Button>
      </Box>
      <Section
        title={fortress.name}
        buttons={
          <>
            <FortressButton row={fortress} />
            {!!roster?.members.some((m) => m.you && !m.leader) && (
              <Button.Confirm
                icon="sign-out-alt"
                tooltip="Leave it for good"
                onClick={() => act('leave', { id: fortress.id })}
              >
                Leave
              </Button.Confirm>
            )}
          </>
        }
      >
        {rowText(fortress)}
        {!!fortress.private && <Chip tone="quiet">private</Chip>}
        {!!fortress.refusal && (
          <Box mt={0.5} color="average">
            {fortress.refusal}
          </Box>
        )}
      </Section>
      {!!roster && (
        <Tabs>
          <Tabs.Tab
            selected={shown === 'players'}
            onClick={() => setTab('players')}
          >
            Players
          </Tabs.Tab>
          <Tabs.Tab
            selected={shown === 'chronicle'}
            onClick={() => setTab('chronicle')}
          >
            Chronicle
          </Tabs.Tab>
          {!!(roster.manage || roster.admin) && (
            <Tabs.Tab
              selected={shown === 'settings'}
              onClick={() => setTab('settings')}
            >
              Settings
            </Tabs.Tab>
          )}
        </Tabs>
      )}
      {shown === 'players' && !!roster && (
        <PlayersTab fortress={fortress} roster={roster} />
      )}
      {shown === 'settings' && !!roster && (
        <SettingsTab fortress={fortress} roster={roster} />
      )}
      {shown === 'chronicle' && (
        <Section title={roster ? undefined : 'Chronicle'}>
          {chronicle.length === 0 && (
            <Nothing>Nothing has been written yet.</Nothing>
          )}
          {[...chronicle].reverse().map((entry, i) => (
            <Line key={i} name={entry.text} text={entry.time} />
          ))}
        </Section>
      )}
    </>
  );
};

export const FortressesPage = () => {
  const { data } = useBackend<Data>();
  return data.fortress ? (
    <FortressDetail key={data.fortress.id} fortress={data.fortress} />
  ) : (
    <FortressList rows={data.fortresses || []} />
  );
};
