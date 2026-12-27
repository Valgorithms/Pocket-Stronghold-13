import { Button, Dropdown, NoticeBox, Section } from 'tgui-core/components';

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
  dwarves: (DwarfRef & { is_npc?: boolean })[];
  positions: Position[];
  mandates: Mandate[];
  election_active: boolean;
};

/** What each position is for, for someone who has never held one. */
const DUTIES: Record<string, string> = {
  broker: 'Trades with the caravans.',
  'militia commander': 'Raises the squads and orders them about.',
  manager: 'Posts orders and marks out work, rooms and burrows.',
  sheriff: 'Judges crimes and appoints the guards.',
  'chief medical dwarf': 'Looks after the wounded.',
  mayor: 'Leads the fortress. The dwarves elect one.',
};

const PositionLine = (props: { position: Position }) => {
  const { act, data } = useBackend<Data>();
  const { is_leader, dwarves = [] } = data;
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
                ...dwarves.map((dwarf) => ({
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

export const NoblesPage = () => {
  const { data } = useBackend<Data>();
  const { positions = [], mandates = [], election_active } = data;
  return (
    <>
      {!!election_active && (
        <NoticeBox info>The dwarves are electing a mayor.</NoticeBox>
      )}
      <Section title="Mandates">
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
