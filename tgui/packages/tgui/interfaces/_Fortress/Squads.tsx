import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  Section,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Nothing, plural, sentence } from '../common/dwarf/parts';
import {
  type MissionData,
  type SquadMission,
  SquadMissions,
} from '../common/SquadMissions';

type Member = {
  key: string;
  name: string;
  captain: boolean;
  here: boolean;
  ready: boolean;
};

type Squad = {
  id: string;
  name: string;
  members: Member[];
  uniform: string[];
  order: string;
  where: string | null;
  patrol: number;
  target: string | null;
  mine: boolean;
  can_order: boolean;
  mission?: SquadMission | null;
};

type Named = {
  name: string;
  ref: string;
};

type Data = MissionData & {
  squads: Squad[];
  commander: boolean;
  commander_name: string | null;
  max_squads: number;
  max_members: number;
  missing?: string[];
  free: Named[];
  targets?: Named[];
};

const ORDER_WORDS: Record<string, string> = {
  station: 'Hold the post',
  'call to arms': 'Come to arms',
  train: 'Train',
  patrol: 'Patrol',
  kill: 'Kill',
  mission: 'Gather for a mission',
};

const orderText = (squad: Squad) =>
  squad.order === 'none'
    ? 'No orders.'
    : `${ORDER_WORDS[squad.order] || sentence(squad.order)}${squad.target ? ` ${squad.target}` : ''}, ${squad.where}.`;

const MemberLine = (props: { squad: Squad; member: Member }) => {
  const { act, data } = useBackend<Data>();
  const { squad, member } = props;
  const params = { id: squad.id, key: member.key };
  return (
    <Line
      icon={member.captain ? 'star' : 'user'}
      name={
        <>
          {member.name}
          {!!member.captain && <Chip>captain</Chip>}
          {!member.here && <Chip tone="quiet">away</Chip>}
          {!!member.here && !!member.ready && <Chip tone="good">ready</Chip>}
        </>
      }
      buttons={
        !!data.commander && (
          <>
            {!member.captain && (
              <Button icon="star" onClick={() => act('captain', params)}>
                Make captain
              </Button>
            )}
            <Button
              icon="user-minus"
              tooltip="Take them out of the squad"
              onClick={() => act('remove', params)}
            />
          </>
        )
      }
    />
  );
};

const Orders = (props: { squad: Squad }) => {
  const { act, data } = useBackend<Data>();
  const { targets = [] } = data;
  const { squad } = props;
  const order = (name: string, params = {}) =>
    act('order', { id: squad.id, order: name, ...params });
  return (
    <Box className="Fold">
      <Box className="Choices">
        <Button
          icon="flag"
          selected={squad.order === 'station'}
          tooltip="Hold the spot where you stand."
          onClick={() => order('station')}
        >
          Station here
        </Button>
        <Button
          icon="bullhorn"
          selected={squad.order === 'call to arms'}
          tooltip="Every member comes to you now."
          onClick={() => order('call to arms')}
        >
          Call to arms
        </Button>
        <Button
          icon="shield-alt"
          selected={squad.order === 'train'}
          tooltip="Practise in the nearest barracks until they stand down."
          onClick={() => order('train')}
        >
          Train
        </Button>
        <Button
          icon="route"
          selected={squad.order === 'patrol'}
          disabled={squad.patrol < 2}
          tooltip="Walk the route round and round. It needs two spots or more."
          onClick={() => order('patrol')}
        >
          Patrol
        </Button>
        {targets.length > 0 && (
          <Dropdown
            width="16rem"
            placeholder="Kill..."
            selected=""
            options={targets.map((target) => ({
              displayText: target.name,
              value: target.ref,
            }))}
            onSelected={(target) => order('kill', { target })}
          />
        )}
        <Button
          icon="times"
          disabled={squad.order === 'none'}
          onClick={() => order('none')}
        >
          Stand down
        </Button>
      </Box>
      <Box className="Form" mt={1}>
        <Box color="label">Patrol route: {plural(squad.patrol, 'spot')}</Box>
        <Button
          icon="map-marker-alt"
          tooltip="Add the spot where you stand to the route."
          onClick={() => act('patrol_add', { id: squad.id })}
        >
          Add this spot
        </Button>
        <Button
          icon="eraser"
          disabled={squad.patrol === 0}
          onClick={() => act('patrol_clear', { id: squad.id })}
        >
          Clear
        </Button>
        {targets.length === 0 && (
          <Box className="Form__grow" color="label" textAlign="right">
            You see no enemy to kill.
          </Box>
        )}
      </Box>
    </Box>
  );
};

const SquadView = (props: { squad: Squad }) => {
  const { act, data } = useBackend<Data>();
  const { commander, free = [], max_members, missing = [] } = data;
  const { squad } = props;
  return (
    <Section
      title={`${squad.name}${squad.mine ? ' (yours)' : ''}`}
      buttons={
        <>
          {!!squad.mine && (
            <Button.Confirm
              icon="sign-out-alt"
              onClick={() => act('leave', { id: squad.id })}
            >
              Leave
            </Button.Confirm>
          )}
          {!!commander && (
            <Button.Confirm
              icon="trash"
              onClick={() => act('disband', { id: squad.id })}
            >
              Disband
            </Button.Confirm>
          )}
        </>
      }
    >
      <Box mb={1}>{orderText(squad)}</Box>
      {!!squad.can_order && <Orders squad={squad} />}
      <Box mt={1} mb={1}>
        <Box as="span" color="label">
          Uniform:{' '}
        </Box>
        {squad.uniform.join(', ') || 'none set'}
        {!!squad.mine && missing.length > 0 && (
          <Box color="average">You lack {missing.join(', ')}.</Box>
        )}
      </Box>
      {squad.members.length === 0 && (
        <Nothing>Nobody serves in it yet.</Nothing>
      )}
      {squad.members.map((member) => (
        <MemberLine key={member.key} squad={squad} member={member} />
      ))}
      {!!commander && (
        <Box className="Form" mt={1}>
          {free.length > 0 && squad.members.length < max_members && (
            <Dropdown
              width="16rem"
              placeholder="Add a dwarf..."
              selected=""
              options={free.map((dwarf) => ({
                displayText: dwarf.name,
                value: dwarf.ref,
              }))}
              onSelected={(ref) => act('add', { id: squad.id, ref })}
            />
          )}
          <Button
            icon="tshirt"
            tooltip="The uniform becomes what you are wearing now."
            onClick={() => act('uniform', { id: squad.id })}
          >
            Uniform like mine
          </Button>
          <Box color="label">
            {squad.members.length} of {max_members} members
          </Box>
        </Box>
      )}
    </Section>
  );
};

export const SquadsPage = () => {
  const { act, data } = useBackend<Data>();
  const { squads = [], commander, commander_name, max_squads } = data;
  const [name, setName] = useState('');
  const raise = () => {
    act('create', { name });
    setName('');
  };
  return (
    <>
      <NoticeBox info>
        {commander_name
          ? `${commander_name} is the militia commander.`
          : 'There is no militia commander, so the leader commands the squads.'}
      </NoticeBox>
      {squads.map((squad) => (
        <SquadView key={squad.id} squad={squad} />
      ))}
      {squads.length === 0 && !commander && (
        <Section>
          <Nothing>The fortress has no squads.</Nothing>
        </Section>
      )}
      {!!commander && (
        <Section title="Raise a squad">
          <Box className="Form">
            <Box className="Form__grow">
              <Input
                fluid
                value={name}
                maxLength={31}
                placeholder="Its name, if you like"
                onChange={setName}
              />
            </Box>
            <Button
              icon="plus"
              disabled={squads.length >= max_squads}
              onClick={raise}
            >
              Raise
            </Button>
          </Box>
          <Box color="label" mt={1}>
            {squads.length} of {plural(max_squads, 'squad')}. A bigger fortress
            can have more.
          </Box>
        </Section>
      )}
      <SquadMissions data={data} squads={squads} act={act} />
    </>
  );
};
