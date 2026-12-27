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
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import {
  type MissionData,
  type SquadMission,
  SquadMissions,
} from './common/SquadMissions';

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

type FreeDwarf = {
  name: string;
  ref: string;
};

type Target = {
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
  free: FreeDwarf[];
  targets?: Target[];
};

const SquadView = (props: { squad: Squad }) => {
  const { act, data } = useBackend<Data>();
  const { commander, free, max_members, missing, targets = [] } = data;
  const { squad } = props;
  const freeNames = free.map((dwarf) => dwarf.name);
  return (
    <Section
      title={`${squad.name}${squad.mine ? ' (your squad)' : ''}`}
      buttons={
        <>
          {!!squad.mine && (
            <Button
              icon="sign-out-alt"
              onClick={() => act('leave', { id: squad.id })}
            >
              Leave
            </Button>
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
      <LabeledList>
        <LabeledList.Item label="Orders">
          {squad.order === 'none'
            ? 'None'
            : `${squad.order}${squad.target ? ` ${squad.target}` : ''}: ${squad.where}`}
        </LabeledList.Item>
        <LabeledList.Item label="Uniform">
          {squad.uniform.length ? squad.uniform.join(', ') : 'None set'}
        </LabeledList.Item>
        {!!squad.mine && !!missing && missing.length > 0 && (
          <LabeledList.Item label="You lack" color="bad">
            {missing.join(', ')}
          </LabeledList.Item>
        )}
        <LabeledList.Item
          label={`Members (${squad.members.length}/${max_members})`}
        >
          {squad.members.length === 0 && 'Nobody yet'}
          {squad.members.map((member) => (
            <Box key={member.key}>
              {member.name}
              {!!member.captain && ', captain'}
              {!member.here && ', away'}
              {!!member.ready && ', ready'}{' '}
              {!!commander && !member.captain && (
                <Button
                  compact
                  icon="star"
                  onClick={() =>
                    act('captain', { id: squad.id, key: member.key })
                  }
                >
                  Make captain
                </Button>
              )}
              {!!commander && (
                <Button
                  compact
                  icon="user-minus"
                  onClick={() =>
                    act('remove', { id: squad.id, key: member.key })
                  }
                >
                  Remove
                </Button>
              )}
            </Box>
          ))}
        </LabeledList.Item>
      </LabeledList>
      {!!squad.can_order && (
        <Stack mt={1}>
          <Stack.Item>
            <Button
              icon="flag"
              tooltip="Hold the spot where you stand."
              onClick={() => act('order', { id: squad.id, order: 'station' })}
            >
              Station here
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="bullhorn"
              color="bad"
              tooltip="Every member comes to you now."
              onClick={() =>
                act('order', { id: squad.id, order: 'call to arms' })
              }
            >
              Call to arms
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="times"
              disabled={squad.order === 'none'}
              onClick={() => act('order', { id: squad.id, order: 'none' })}
            >
              Stand down
            </Button>
          </Stack.Item>
        </Stack>
      )}
      {!!squad.can_order && (
        <Stack mt={1} align="center">
          <Stack.Item>
            <Button
              icon="shield-alt"
              tooltip="Practise in the nearest barracks until stood down."
              onClick={() => act('order', { id: squad.id, order: 'train' })}
            >
              Train
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Dropdown
              placeholder="Kill..."
              selected=""
              disabled={targets.length === 0}
              options={targets.map((target) => ({
                displayText: target.name,
                value: target.ref,
              }))}
              onSelected={(value) =>
                act('order', { id: squad.id, order: 'kill', target: value })
              }
            />
          </Stack.Item>
          {targets.length === 0 && (
            <Stack.Item color="label">You see no enemy to kill.</Stack.Item>
          )}
        </Stack>
      )}
      {!!squad.can_order && (
        <Stack mt={1} align="center">
          <Stack.Item>
            <Button
              icon="route"
              disabled={squad.patrol < 2}
              tooltip="Walk the route round and round. It needs at least two spots."
              onClick={() => act('order', { id: squad.id, order: 'patrol' })}
            >
              Patrol
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="map-marker-alt"
              tooltip="Add the spot where you stand to the route."
              onClick={() => act('patrol_add', { id: squad.id })}
            >
              Add this spot
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="eraser"
              disabled={squad.patrol === 0}
              onClick={() => act('patrol_clear', { id: squad.id })}
            >
              Clear route
            </Button>
          </Stack.Item>
          <Stack.Item color="label">
            {squad.patrol} {squad.patrol === 1 ? 'spot' : 'spots'} on the route
          </Stack.Item>
        </Stack>
      )}
      {!!commander && (
        <Stack mt={1}>
          <Stack.Item>
            <Dropdown
              placeholder="Add a member..."
              selected=""
              disabled={
                freeNames.length === 0 || squad.members.length >= max_members
              }
              options={freeNames}
              onSelected={(value) => {
                const dwarf = free.find((entry) => entry.name === value);
                if (dwarf) {
                  act('add', { id: squad.id, ref: dwarf.ref });
                }
              }}
            />
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="tshirt"
              tooltip="The squad's uniform becomes what you are wearing."
              onClick={() => act('uniform', { id: squad.id })}
            >
              Uniform from mine
            </Button>
          </Stack.Item>
        </Stack>
      )}
    </Section>
  );
};

export const _Squads = () => {
  const { act, data } = useBackend<Data>();
  const { squads = [], commander, commander_name, max_squads } = data;
  const [name, setName] = useState('');
  return (
    <Window width={520} height={600}>
      <Window.Content scrollable>
        <NoticeBox info>
          {commander_name
            ? `${commander_name} is the militia commander.`
            : 'The fortress has no militia commander, so its leader commands the squads.'}
        </NoticeBox>
        {!!commander && (
          <Section title={`Raise a squad (${squads.length}/${max_squads})`}>
            <Stack>
              <Stack.Item grow>
                <Input
                  fluid
                  value={name}
                  maxLength={31}
                  placeholder="Squad name"
                  onChange={(value) => setName(value)}
                />
              </Stack.Item>
              <Stack.Item>
                <Button
                  icon="plus"
                  disabled={squads.length >= max_squads}
                  onClick={() => {
                    act('create', { name });
                    setName('');
                  }}
                >
                  Raise
                </Button>
              </Stack.Item>
            </Stack>
          </Section>
        )}
        {squads.length === 0 && (
          <NoticeBox>The fortress has no squads.</NoticeBox>
        )}
        {squads.map((squad) => (
          <SquadView key={squad.id} squad={squad} />
        ))}
        <SquadMissions data={data} squads={squads} act={act} />
      </Window.Content>
    </Window>
  );
};
