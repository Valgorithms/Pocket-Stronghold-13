import {
  Box,
  Button,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
  Table,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type FortressEntry = {
  id: string;
  name: string;
  owner: string;
  state: string;
  requests: number;
  yours: BooleanLike;
};

type Member = {
  key: string;
  leader: BooleanLike;
  online: BooleanLike;
  days: number | null;
  visits: number;
  works: BooleanLike;
};

type Dated = {
  key: string;
  when: string;
};

type Fortress = {
  id: string;
  name: string;
  owner: string;
  state: string;
  status: 'queued' | 'loading' | 'running' | 'parked';
  stopping: BooleanLike;
  updating: BooleanLike;
  public: BooleanLike;
  open_to_all: BooleanLike;
  leader_only: BooleanLike;
  ai_work: BooleanLike;
  members: Member[];
  whitelist: string[];
  requests: Dated[];
  banned: Dated[];
  can_manage: BooleanLike;
  can_join: BooleanLike;
  wake_refusal: string | null;
};

type Data = {
  fortresses: FortressEntry[];
  admin: BooleanLike;
  allow_private: BooleanLike;
  away_days: number;
  me: string;
  fortress?: Fortress;
};

const seen = (member: Member) => {
  if (member.online) {
    return 'online';
  }
  if (member.days === null) {
    return 'never';
  }
  if (member.days === 0) {
    return 'today';
  }
  return `${member.days} day${member.days === 1 ? '' : 's'} ago`;
};

export const _FortressRoster = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Window theme="dwarf" width={820} height={560}>
      <Window.Content>
        <Stack fill>
          <Stack.Item width="230px">
            <Section
              fill
              scrollable
              title={data.admin ? 'All fortresses' : 'Your fortresses'}
            >
              {data.fortresses.length === 0 && (
                <Box color="label">
                  You belong to no fortress yet. Embark, or join one from the
                  fortress board.
                </Box>
              )}
              {data.fortresses.map((entry) => (
                <Button
                  key={entry.id}
                  fluid
                  selected={data.fortress?.id === entry.id}
                  color={entry.requests ? 'average' : undefined}
                  tooltip={`${entry.owner}, ${entry.state}`}
                  onClick={() => act('select', { id: entry.id })}
                >
                  {entry.name}
                  {entry.requests ? ` (${entry.requests} asking)` : ''}
                </Button>
              ))}
            </Section>
          </Stack.Item>
          <Stack.Item grow>
            {data.fortress ? (
              <FortressPanel fortress={data.fortress} />
            ) : (
              <Section fill>
                <Box color="label">Pick a fortress on the left.</Box>
              </Section>
            )}
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};

// Why an admin can't shut this fortress down right now, or null.
const stopRefusal = (fortress: Fortress) => {
  if (fortress.stopping) {
    return 'It is already shutting down.';
  }
  if (fortress.status === 'parked') {
    return 'It is already asleep.';
  }
  if (fortress.status === 'loading') {
    return 'It is still starting up. Shut it down once it is running.';
  }
  return null;
};

// Why an admin can't update this fortress right now, or null.
const updateRefusal = (fortress: Fortress) => {
  if (fortress.stopping) {
    return 'It is shutting down, and starts on the latest build when woken.';
  }
  if (fortress.updating) {
    return 'It is already updating.';
  }
  if (fortress.status === 'loading') {
    return 'It is starting up, on the latest build already.';
  }
  if (fortress.status === 'queued') {
    return 'It starts on the latest build when it gets a slot.';
  }
  return null;
};

// Why an admin can't delete this fortress right now, or null.
const deleteRefusal = (fortress: Fortress) => {
  if (fortress.status === 'running' || fortress.status === 'loading') {
    return 'Shut it down first. It can be deleted once it is asleep.';
  }
  return null;
};

const FortressPanel = (props: { fortress: Fortress }) => {
  const { act, data } = useBackend<Data>();
  const { fortress } = props;
  const manage = !!fortress.can_manage;
  const leader = fortress.owner === data.me;
  return (
    <Section
      fill
      scrollable
      title={fortress.name}
      buttons={
        <>
          {!!fortress.can_join && (
            <Button
              icon="door-open"
              disabled={!!fortress.wake_refusal}
              tooltip={fortress.wake_refusal || undefined}
              onClick={() => act('join')}
            >
              Go there
            </Button>
          )}
          {manage && (
            <Button icon="user-plus" onClick={() => act('invite')}>
              Invite
            </Button>
          )}
          {!leader && fortress.members.some((m) => m.key === data.me) && (
            <Button.Confirm icon="sign-out-alt" onClick={() => act('leave')}>
              Leave
            </Button.Confirm>
          )}
        </>
      }
    >
      <LabeledList>
        <LabeledList.Item label="Leader">{fortress.owner}</LabeledList.Item>
        <LabeledList.Item label="State">{fortress.state}</LabeledList.Item>
        <LabeledList.Item label="Who may join">
          {fortress.public ? 'Anyone' : 'Only listed players'}
          {manage && !!data.allow_private && (
            <Button
              ml={1}
              compact
              onClick={() =>
                act('public', { value: fortress.open_to_all ? 0 : 1 })
              }
            >
              {fortress.open_to_all ? 'Make private' : 'Make public'}
            </Button>
          )}
        </LabeledList.Item>
        <LabeledList.Item label="Waking it">
          {fortress.leader_only
            ? 'Only while the leader is online'
            : 'Any member'}
          {manage && (
            <Button
              ml={1}
              compact
              onClick={() =>
                act('leader_only', { value: fortress.leader_only ? 0 : 1 })
              }
            >
              {fortress.leader_only ? 'Let any member' : 'Only while online'}
            </Button>
          )}
        </LabeledList.Item>
        <LabeledList.Item label="Unclaimed dwarves">
          {fortress.ai_work ? 'Work on their own' : 'Sleep until claimed'}
          {manage && (
            <Button
              ml={1}
              compact
              onClick={() =>
                act('ai_work', { value: fortress.ai_work ? 0 : 1 })
              }
            >
              {fortress.ai_work ? 'Let them sleep' : 'Let them work'}
            </Button>
          )}
        </LabeledList.Item>
        {!!data.admin && (
          <LabeledList.Item label="Admin">
            <Button
              compact
              icon="power-off"
              disabled={!!stopRefusal(fortress)}
              tooltip={
                stopRefusal(fortress) ||
                (fortress.status === 'queued'
                  ? 'Take it out of the line for a slot'
                  : 'Save it and put it to sleep')
              }
              onClick={() => act('shut_down')}
            >
              Shut down
            </Button>
            <Button
              compact
              icon="sync-alt"
              disabled={!!updateRefusal(fortress)}
              tooltip={
                updateRefusal(fortress) ||
                (fortress.status === 'parked'
                  ? 'Start it on the latest build, save it and let it sleep'
                  : 'Save it, update it and start it again')
              }
              onClick={() => act('update')}
            >
              Update
            </Button>
            <Button
              compact
              icon="trash"
              color="bad"
              disabled={!!deleteRefusal(fortress)}
              tooltip={
                deleteRefusal(fortress) ||
                'Erase the fortress and its world save for good'
              }
              onClick={() => act('delete')}
            >
              Delete
            </Button>
          </LabeledList.Item>
        )}
      </LabeledList>
      <Box mt={1} color="label">
        If the leader is away for {data.away_days} days, the member seen most
        often in that time takes the lead.
      </Box>
      {!!fortress.wake_refusal && (
        <NoticeBox mt={1}>{fortress.wake_refusal}</NoticeBox>
      )}
      <Section title="Members" mt={1}>
        <Table>
          <Table.Row header>
            <Table.Cell>Player</Table.Cell>
            <Table.Cell>Last seen</Table.Cell>
            <Table.Cell collapsing>Visits</Table.Cell>
            <Table.Cell collapsing>While away</Table.Cell>
            {manage && <Table.Cell collapsing />}
          </Table.Row>
          {fortress.members.map((member) => (
            <Table.Row key={member.key} className="candystripe">
              <Table.Cell>
                {member.key}
                {member.leader ? ' (leader)' : ''}
              </Table.Cell>
              <Table.Cell color={member.online ? 'good' : undefined}>
                {seen(member)}
              </Table.Cell>
              <Table.Cell collapsing>{member.visits}</Table.Cell>
              <Table.Cell collapsing>
                {manage || member.key === data.me ? (
                  <Button
                    compact
                    icon={member.works ? 'hammer' : 'bed'}
                    tooltip="What this player's dwarf does while they are away"
                    onClick={() =>
                      act('dwarf_works', {
                        key: member.key,
                        value: member.works ? 0 : 1,
                      })
                    }
                  >
                    {member.works ? 'Works' : 'Sleeps'}
                  </Button>
                ) : member.works ? (
                  'Works'
                ) : (
                  'Sleeps'
                )}
              </Table.Cell>
              {manage && (
                <Table.Cell collapsing>
                  {!member.leader && (
                    <PlayerButtons playerKey={member.key} canLead />
                  )}
                </Table.Cell>
              )}
            </Table.Row>
          ))}
        </Table>
      </Section>
      {(fortress.whitelist.length > 0 || manage) && (
        <Section title="Invited and approved">
          {fortress.whitelist.length === 0 && (
            <Box color="label">Nobody yet.</Box>
          )}
          <Table>
            {fortress.whitelist.map((key) => (
              <Table.Row key={key} className="candystripe">
                <Table.Cell>{key}</Table.Cell>
                {manage && (
                  <Table.Cell collapsing>
                    <PlayerButtons playerKey={key} />
                  </Table.Cell>
                )}
              </Table.Row>
            ))}
          </Table>
        </Section>
      )}
      {manage && (
        <Section title="Asking to join">
          {fortress.requests.length === 0 && (
            <Box color="label">No requests.</Box>
          )}
          <Table>
            {fortress.requests.map((request) => (
              <Table.Row key={request.key} className="candystripe">
                <Table.Cell>{request.key}</Table.Cell>
                <Table.Cell color="label">{request.when}</Table.Cell>
                <Table.Cell collapsing>
                  <Button
                    icon="check"
                    color="good"
                    onClick={() => act('approve', { key: request.key })}
                  >
                    Approve
                  </Button>
                  <Button
                    icon="times"
                    color="bad"
                    onClick={() => act('reject', { key: request.key })}
                  >
                    Reject
                  </Button>
                </Table.Cell>
              </Table.Row>
            ))}
          </Table>
        </Section>
      )}
      {manage && (
        <Section title="Banned">
          {fortress.banned.length === 0 && (
            <Box color="label">Nobody is banned.</Box>
          )}
          <Table>
            {fortress.banned.map((ban) => (
              <Table.Row key={ban.key} className="candystripe">
                <Table.Cell>{ban.key}</Table.Cell>
                <Table.Cell color="label">{ban.when}</Table.Cell>
                <Table.Cell collapsing>
                  <Button onClick={() => act('unban', { key: ban.key })}>
                    Lift ban
                  </Button>
                </Table.Cell>
              </Table.Row>
            ))}
          </Table>
        </Section>
      )}
    </Section>
  );
};

const PlayerButtons = (props: { playerKey: string; canLead?: boolean }) => {
  const { act } = useBackend<Data>();
  const { playerKey, canLead } = props;
  return (
    <>
      {canLead && (
        <Button.Confirm
          compact
          icon="crown"
          tooltip="Hand over the lead"
          onClick={() => act('lead', { key: playerKey })}
        />
      )}
      <Button.Confirm
        compact
        icon="user-minus"
        tooltip="Remove from the list"
        onClick={() => act('remove', { key: playerKey })}
      />
      <Button.Confirm
        compact
        icon="ban"
        color="bad"
        tooltip="Ban"
        onClick={() => act('ban', { key: playerKey })}
      />
    </>
  );
};
