import { ReactNode, useState } from 'react';
import { Box, Icon, Input, Tabs } from 'tgui-core/components';

import { Nothing, sentence } from './parts';

/** Something a recipe takes (needs_data in dwarfs/code/modules/making/pictures.dm). */
export type Need = {
  id: string;
  name: string;
  amount: number;
  picture?: string;
  /** Counted in units instead of pieces. */
  liquid?: boolean;
};

/** Something that can be picked. */
export type Thing = {
  id: string;
  name: string;
  text?: string | null;
  group?: string | null;
  picture: string;
  needs?: Need[];
};

/** A picture the game sent along with the data. */
export const Picture = (props: { data?: string; className?: string }) =>
  props.data ? (
    <img
      alt=""
      className={props.className}
      src={`data:image/png;base64,${props.data}`}
    />
  ) : (
    <span className={props.className}>
      <Icon name="tint" />
    </span>
  );

/** The groups of the things, in the order given, and the ones it doesn't name after them. */
export const groupsOf = (things: Thing[], order: string[] = []) => {
  const found = things
    .map((thing) => thing.group || '')
    .filter((group, i, all) => all.indexOf(group) === i);
  return [
    ...order.filter((group) => found.includes(group)),
    ...found.filter((group) => !order.includes(group)),
  ];
};

/**
 * Pictures of things to pick from on the left, and the chosen one on the right with what the window has
 * to say about it.
 */
export const Catalogue = (props: {
  things: Thing[];
  chosen?: Thing;
  onChoose: (id: string) => void;
  /** Why nothing else can be picked now. */
  locked?: string | null;
  /** The groups in the order of their tabs, with the name each goes by. */
  groups?: Record<string, string>;
  /** What stands on the right while nothing is chosen. */
  empty: string;
  children?: ReactNode;
}) => {
  const { things, chosen, onChoose, locked, groups = {}, empty } = props;
  const [search, setSearch] = useState('');
  const [opened, setOpened] = useState<string | null>(null);
  const tabs = groupsOf(things, Object.keys(groups));
  const tab =
    opened !== null && tabs.includes(opened)
      ? opened
      : chosen?.group || tabs[0];
  const shown = things.filter((thing) =>
    search
      ? thing.name.toLowerCase().includes(search.toLowerCase())
      : (thing.group || '') === (tab || ''),
  );
  if (!things.length) {
    return <Nothing>{empty}</Nothing>;
  }
  return (
    <Box className="Catalogue">
      <Box className="Catalogue__side">
        {things.length > 12 && (
          <Input
            fluid
            placeholder="Search by name"
            value={search}
            onChange={setSearch}
          />
        )}
        {tabs.length > 1 && !search && (
          <Tabs>
            {tabs.map((group) => (
              <Tabs.Tab
                key={group}
                selected={group === tab}
                onClick={() => setOpened(group)}
              >
                {groups[group] || sentence(group) || 'Other'}
              </Tabs.Tab>
            ))}
          </Tabs>
        )}
        <Box className="Things">
          {shown.map((thing) => (
            <button
              key={thing.id}
              type="button"
              className={`Things__one${thing.id === chosen?.id ? ' Things__one--chosen' : ''}`}
              disabled={!!locked && thing.id !== chosen?.id}
              title={locked && thing.id !== chosen?.id ? locked : undefined}
              onClick={() => onChoose(thing.id)}
            >
              <Picture className="Things__picture" data={thing.picture} />
              <span className="Things__name">{sentence(thing.name)}</span>
            </button>
          ))}
          {!shown.length && <Nothing>Nothing by that name.</Nothing>}
        </Box>
      </Box>
      <Box className="Catalogue__chosen">
        {chosen ? (
          <>
            <Picture className="Catalogue__picture" data={chosen.picture} />
            <Box className="Catalogue__name">{sentence(chosen.name)}</Box>
            {!!chosen.text && (
              <Box className="Catalogue__text">{sentence(chosen.text)}</Box>
            )}
            {props.children}
          </>
        ) : (
          <Nothing>{empty}</Nothing>
        )}
      </Box>
    </Box>
  );
};

/** What a thing takes, and how much of it is there already when have is given. */
export const Needs = (props: {
  needs: Need[];
  have?: Record<string, number>;
}) => (
  <Box className="Needs">
    {props.needs.map((need) => {
      const there = props.have?.[need.id] || 0;
      const enough = there >= need.amount;
      return (
        <Box key={need.id} className="Needs__one">
          <Picture className="Needs__picture" data={need.picture} />
          <Box className="Needs__name">{sentence(need.name)}</Box>
          <Box
            className={`Needs__amount${enough ? ' Needs__amount--full' : ''}`}
          >
            {props.have
              ? `${there} of ${need.amount}`
              : `${need.amount}${need.liquid ? (need.amount === 1 ? ' unit' : ' units') : ''}`}
            {!!props.have && !!enough && <Icon name="check" ml={0.5} mr={0} />}
          </Box>
        </Box>
      );
    })}
  </Box>
);
