import { Box, Button, Dropdown, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import {
  amount,
  Chip,
  Line,
  Nothing,
  sentence,
  Tile,
  Tiles,
} from '../common/dwarf/parts';
import { startPlanWith } from './Plan';
import { Counted, DwarfRef, HubData } from './types';

type Zone = {
  id: string;
  name: string;
  kind: string;
  goods: boolean;
  room: boolean;
  color: string;
  width: number;
  height: number;
  where: string | null;
  holds: Counted[];
  words: string | null;
  owner: string | null;
  occupied: boolean;
  craft: string | null;
};

type Data = HubData & {
  zones: Zone[];
  dwarves: DwarfRef[];
  crafts: { key: string; name: string }[];
  max_zones: number;
  zone_count: number;
};

const holdsText = (holds: Counted[]) =>
  holds.map((entry) => `${amount(entry.count)} ${entry.kind}`).join(', ');

const ZoneLine = (props: { zone: Zone }) => {
  const { act, data } = useBackend<Data>();
  const { hub, dwarves = [], crafts = [] } = data;
  const { zone } = props;
  const inside = zone.words || holdsText(zone.holds) || 'empty';
  return (
    <Line
      icon="square"
      iconColor={zone.color}
      name={
        <>
          {zone.name}
          {zone.name.toLowerCase() !== zone.kind && (
            <Chip tone="quiet">{zone.kind}</Chip>
          )}
        </>
      }
      text={`${sentence(inside)}. ${zone.width} by ${zone.height}${zone.where ? `, ${zone.where}` : ''}.`}
      buttons={
        !!hub.can_manage && (
          <>
            {!!zone.room && !zone.occupied && (
              <Dropdown
                width="12rem"
                placeholder="Give it to..."
                selected=""
                options={[
                  { displayText: 'Nobody', value: '' },
                  ...dwarves.map((dwarf) => ({
                    displayText: dwarf.name,
                    value: dwarf.key,
                  })),
                ]}
                onSelected={(key) => act('assign_room', { id: zone.id, key })}
              />
            )}
            {zone.kind === 'guildhall' && (
              <Dropdown
                width="12rem"
                selected={zone.craft || ''}
                displayText={
                  crafts.find((craft) => craft.key === zone.craft)?.name ||
                  'Every craft'
                }
                options={[
                  { displayText: 'Every craft', value: '' },
                  ...crafts.map((craft) => ({
                    displayText: craft.name,
                    value: craft.key,
                  })),
                ]}
                onSelected={(craft) =>
                  act('hall_craft', { id: zone.id, craft })
                }
              />
            )}
            <Button.Confirm
              icon="trash"
              tooltip="Remove it"
              confirmContent="Sure?"
              onClick={() => act('remove_zone', { id: zone.id })}
            />
          </>
        )
      }
    />
  );
};

export const StocksPage = () => {
  const { act, data } = useBackend<Data>();
  const { hub, zones = [], max_zones, zone_count } = data;
  const totals: Record<string, number> = {};
  for (const zone of zones) {
    if (zone.goods) {
      for (const entry of zone.holds) {
        totals[entry.kind] = (totals[entry.kind] || 0) + entry.count;
      }
    }
  }
  const kinds = Object.keys(totals).sort((a, b) => totals[b] - totals[a]);
  const markOut = (tool: 'stockpile' | 'zone') => (
    <Button
      icon="map"
      onClick={() => {
        startPlanWith(tool);
        act('hub_page', { page: 'plan' });
      }}
    >
      Mark one out
    </Button>
  );
  const groups = [
    {
      title: 'Stockpiles',
      zones: zones.filter((zone) => zone.goods),
      none: 'The fortress has no stockpiles yet.',
      buttons: !!hub.can_manage && (
        <>
          <Button
            icon="dolly"
            tooltip="Post an order for each stockpile whose goods lie about elsewhere."
            onClick={() => act('haul')}
          >
            Order hauling
          </Button>
          {markOut('stockpile')}
        </>
      ),
    },
    {
      title: 'Places',
      zones: zones.filter((zone) => !zone.goods && !zone.room),
      none: 'No pasture, tavern, temple, barracks, guildhall, library or museum yet.',
      buttons: !!hub.can_manage && markOut('zone'),
    },
    {
      title: 'Rooms',
      zones: zones.filter((zone) => zone.room),
      none: 'No dwarf has a room of their own yet.',
      buttons: !!hub.can_manage && markOut('zone'),
    },
  ];
  return (
    <>
      {kinds.length > 0 && (
        <Tiles>
          {kinds.map((kind) => (
            <Tile key={kind} value={amount(totals[kind])} label={kind} />
          ))}
        </Tiles>
      )}
      {groups.map((group) => (
        <Section
          key={group.title}
          title={group.title}
          buttons={group.buttons || undefined}
        >
          {group.zones.length === 0 && <Nothing>{group.none}</Nothing>}
          {group.zones.map((zone) => (
            <ZoneLine key={zone.id} zone={zone} />
          ))}
        </Section>
      ))}
      <Box color="label">
        {zone_count} of {max_zones} stockpiles and places used.
      </Box>
    </>
  );
};
