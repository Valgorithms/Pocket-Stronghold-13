import { Box, Button, Dropdown, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Meter, Nothing } from '../common/dwarf/parts';
import { DwarfRef } from './types';

type Position = {
  key: string;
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

type Data = {
  is_leader?: boolean;
  dwarves: (DwarfRef & { is_npc?: boolean; child?: boolean })[];
  positions: Position[];
  mandates: Mandate[];
  election: {
    candidates: { key: string; name: string; is_npc: boolean }[];
    /** Whom the one who looks votes for. */
    mine: string | null;
    time_left: string;
  } | null;
  can_mandate: boolean;
};

/** What each position is for, for someone who has never held one. */
const DUTIES: Record<string, string> = {
  broker: 'Trades with the caravans.',
  'militia commander': 'Raises the squads and orders them about.',
  manager: 'Posts orders and marks out work, rooms and burrows.',
  sheriff: 'Judges crimes and appoints the guards.',
  'chief medical dwarf': 'Looks after the wounded.',
  scholar: 'Studies questions in the library and writes down the answers.',
  mayor: 'Leads the fortress. The dwarves elect one.',
};

const PositionLine = (props: { position: Position }) => {
  const { act, data } = useBackend<Data>();
  const { is_leader, dwarves = [] } = data;
  const grown = dwarves.filter((dwarf) => !dwarf.child);
  const { position } = props;
  return (
    <Line
      icon={position.key === 'mayor' ? 'crown' : 'user-tie'}
      name={
        <>
          {position.id}
          {position.unlocked ? (
            <Chip tone={position.holder ? undefined : 'quiet'}>
              {position.holder || 'nobody'}
            </Chip>
          ) : (
            <Chip tone="quiet">
              opens at {position.title_needed.toLowerCase()}
            </Chip>
          )}
        </>
      }
      text={DUTIES[position.key]}
      buttons={
        <>
          {!!position.can_take_over && (
            <Button
              icon="user-check"
              tooltip={
                position.holder
                  ? `Nobody plays ${position.holder}, so you can do the work instead.`
                  : undefined
              }
              onClick={() =>
                act('take_over_position', { position: position.key })
              }
            >
              Take over
            </Button>
          )}
          {!!is_leader && !!position.appointable && (
            <Dropdown
              width="12rem"
              placeholder="Appoint..."
              selected=""
              options={[
                { displayText: 'Nobody', value: '' },
                ...grown.map((dwarf) => ({
                  displayText: dwarf.is_npc
                    ? dwarf.name
                    : `${dwarf.name} (player)`,
                  value: dwarf.key,
                })),
              ]}
              onSelected={(key) =>
                act('appoint_position', { position: position.key, key })
              }
            />
          )}
        </>
      }
    />
  );
};

const Election = () => {
  const { act, data } = useBackend<Data>();
  const { election } = data;
  if (!election) {
    return null;
  }
  return (
    <Section title="Who should be mayor?">
      <Box mb={1}>
        {election.time_left} left. You can change your vote until then.
      </Box>
      {election.candidates.map(({ key, name, is_npc }) => (
        <Line
          key={key}
          icon="user"
          name={
            <>
              {name}
              {!is_npc && <Chip tone="quiet">player</Chip>}
            </>
          }
          buttons={
            <Button
              icon={key === election.mine ? 'check' : 'vote-yea'}
              selected={key === election.mine}
              onClick={() => act('vote', { key })}
            >
              {key === election.mine ? 'Your vote' : 'Vote'}
            </Button>
          }
        />
      ))}
    </Section>
  );
};

export const NoblesPage = () => {
  const { act, data } = useBackend<Data>();
  const { positions = [], mandates = [], can_mandate } = data;
  return (
    <>
      <Election />
      <Section
        title="Mandates"
        buttons={
          !!can_mandate && (
            <Button icon="scroll" onClick={() => act('mandate')}>
              Issue a mandate
            </Button>
          )
        }
      >
        {mandates.length === 0 && (
          <Nothing>The nobles want nothing made.</Nothing>
        )}
        {mandates.map((mandate, index) => (
          <Meter
            key={index}
            label={`${mandate.item_name} for ${mandate.issuer}, ${mandate.time_left} left`}
            value={mandate.made}
            goal={mandate.needed}
          />
        ))}
      </Section>
      <Section title="Positions">
        {positions.map((position) => (
          <PositionLine key={position.key} position={position} />
        ))}
      </Section>
    </>
  );
};
