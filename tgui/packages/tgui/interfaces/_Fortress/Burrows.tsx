import {
  Box,
  Button,
  Dropdown,
  NoticeBox,
  Section,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Nothing, sentence } from '../common/dwarf/parts';
import { startPlanWith } from './Plan';
import { DwarfRef } from './types';

type Burrow = {
  id: string;
  name: string;
  description: string;
  color: string;
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  storey_name: string;
  all_civilians: boolean;
  members: DwarfRef[];
};

type Data = {
  can_manage: boolean;
  civilian_alert_active: boolean;
  active_alert_burrow: string | null;
  max_burrows: number;
  dwarves: DwarfRef[];
  burrows: Burrow[];
};

const BurrowView = (props: { burrow: Burrow }) => {
  const { act, data } = useBackend<Data>();
  const { can_manage, dwarves = [] } = data;
  const { burrow } = props;
  const alert =
    !!data.civilian_alert_active && data.active_alert_burrow === burrow.id;
  const others = dwarves.filter(
    (dwarf) => !burrow.members.some((member) => member.key === dwarf.key),
  );
  return (
    <Section
      title={burrow.name}
      buttons={
        !!can_manage && (
          <>
            {!alert && (
              <Button
                icon="bell"
                color="bad"
                onClick={() =>
                  act('set_alert', { active: true, id: burrow.id })
                }
              >
                Sound the alert
              </Button>
            )}
            <Button.Confirm
              icon="trash"
              tooltip="Remove the burrow"
              confirmContent="Sure?"
              onClick={() => act('delete_burrow', { id: burrow.id })}
            />
          </>
        )
      }
    >
      <Box mb={1}>
        <Box className="Plan__key" style={{ backgroundColor: burrow.color }} />
        {burrow.x2 - burrow.x1 + 1} by {burrow.y2 - burrow.y1 + 1} tiles.{' '}
        {sentence(burrow.storey_name)}.
        {!!burrow.description && ` ${burrow.description}`}
      </Box>
      <Button.Checkbox
        checked={burrow.all_civilians}
        disabled={!can_manage}
        onClick={() =>
          act('toggle_burrow_civilians', {
            id: burrow.id,
            enabled: !burrow.all_civilians,
          })
        }
      >
        Shelters everyone who is not in a squad
      </Button.Checkbox>
      {(burrow.members.length > 0 || !burrow.all_civilians) && (
        <Box color="label" mt={1} mb={0.5}>
          {burrow.members.length
            ? 'These dwarves shelter and work here'
            : 'No dwarf is told to shelter here'}
        </Box>
      )}
      <Box className="Choices">
        {burrow.members.map((member) => (
          <Button
            key={member.key}
            icon={can_manage ? 'times' : undefined}
            disabled={!can_manage}
            tooltip={can_manage ? 'Take them off the list' : undefined}
            onClick={() =>
              act('assign_burrow', {
                id: burrow.id,
                key: member.key,
                assigned: false,
              })
            }
          >
            {member.name}
          </Button>
        ))}
      </Box>
      {!!can_manage && others.length > 0 && (
        <Box mt={1}>
          <Dropdown
            width="16rem"
            placeholder="Add a dwarf..."
            selected=""
            options={others.map((dwarf) => ({
              displayText: dwarf.name,
              value: dwarf.key,
            }))}
            onSelected={(key) =>
              act('assign_burrow', { id: burrow.id, key, assigned: true })
            }
          />
        </Box>
      )}
    </Section>
  );
};

export const BurrowsPage = () => {
  const { act, data } = useBackend<Data>();
  const { can_manage, civilian_alert_active, max_burrows, burrows = [] } = data;
  const shelter = burrows.find(
    (burrow) => burrow.id === data.active_alert_burrow,
  );
  return (
    <>
      {!!civilian_alert_active && (
        <NoticeBox danger>
          <Box className="Form">
            <Box className="Form__grow">
              The alert is sounding: civilians are on their way to{' '}
              {shelter?.name || 'the burrow'}.
            </Box>
            {!!can_manage && (
              <Button icon="bell-slash" onClick={() => act('deactivate_alert')}>
                End the alert
              </Button>
            )}
          </Box>
        </NoticeBox>
      )}
      {burrows.map((burrow) => (
        <BurrowView key={burrow.id} burrow={burrow} />
      ))}
      <Section>
        {burrows.length === 0 && (
          <Nothing>
            {can_manage
              ? 'The fortress has no burrow, so civilians have nowhere to go when danger comes.'
              : 'The fortress has no burrow. The leader and the manager mark them out.'}
          </Nothing>
        )}
        {!!can_manage && (
          <Box className="Form">
            <Button
              icon="map"
              disabled={burrows.length >= max_burrows}
              onClick={() => {
                startPlanWith('burrow');
                act('hub_page', { page: 'plan' });
              }}
            >
              Mark out a burrow
            </Button>
            <Box color="label">
              {burrows.length} of {max_burrows} burrows used.
            </Box>
          </Box>
        )}
      </Section>
    </>
  );
};
