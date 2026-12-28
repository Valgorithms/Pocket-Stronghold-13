import { Button } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, plural } from '../common/dwarf/parts';
import { FortressRow } from './types';

/** The one thing to do with a fortress: go there, ask to join, reclaim it and so on. */
export const FortressButton = (props: { row: FortressRow }) => {
  const { act } = useBackend();
  const { row } = props;
  const { id } = row;
  switch (row.action) {
    case 'go':
      return (
        <Button
          icon="door-open"
          color="good"
          disabled={!!row.refusal}
          tooltip={row.refusal}
          onClick={() => act('go', { id })}
        >
          Go there
        </Button>
      );
    case 'waiting':
      return (
        <Button icon="times" onClick={() => act('stop_waiting', { id })}>
          Stop waiting
        </Button>
      );
    case 'ask':
      return (
        <Button icon="hand-paper" onClick={() => act('ask', { id })}>
          Ask to join
        </Button>
      );
    case 'reclaim':
      return (
        <Button.Confirm
          icon="flag"
          tooltip="Your party becomes its new dwarves, among the ruins and the dead."
          confirmContent="Set out?"
          onClick={() => act('reclaim', { id })}
        >
          Reclaim it
        </Button.Confirm>
      );
    case 'travel':
      return (
        <Button
          icon="hiking"
          color="good"
          onClick={() => act('hub_page', { page: 'adventure' })}
        >
          Pick the next place
        </Button>
      );
    case 'asked':
      return <Chip tone="quiet">asked to join</Chip>;
    case 'road':
      return <Chip tone="quiet">on the road</Chip>;
  }
  return null;
};

const rowIcon = (row: FortressRow) => {
  if (row.fallen) {
    return 'skull';
  }
  return row.place ? 'hiking' : 'mountain';
};

/** What a fortress is and who it belongs to, in one line. */
export const rowText = (row: FortressRow) => {
  const people = plural(row.players, 'player');
  if (row.fallen) {
    return `Fallen. ${row.owner} led it.`;
  }
  if (row.place) {
    const where = row.place === 'on the road' ? row.place : `in ${row.place}`;
    return `${row.owner}'s adventure, ${people}, ${where}${row.place === 'on the road' ? '' : `, ${row.state}`}`;
  }
  return `${row.owner}'s fortress, ${people}, ${row.state}`;
};

export const FortressLine = (props: { row: FortressRow }) => {
  const { act } = useBackend();
  const { row } = props;
  return (
    <Line
      icon={rowIcon(row)}
      name={
        <>
          {row.name}
          {!!row.mine && <Chip>you lead</Chip>}
          {!!row.running && <Chip tone="good">running</Chip>}
          {!!row.private && <Chip tone="quiet">private</Chip>}
        </>
      }
      text={
        row.refusal && row.action === 'go'
          ? `${rowText(row)}. ${row.refusal}`
          : rowText(row)
      }
      buttons={
        <>
          <FortressButton row={row} />
          <Button
            icon="info-circle"
            tooltip="Its players, its chronicle and its settings"
            onClick={() => act('open', { id: row.id })}
          >
            More
          </Button>
        </>
      }
    />
  );
};
