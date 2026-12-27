import { useState } from 'react';
import {
  Box,
  Button,
  Icon,
  Input,
  KeyListener,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Nothing } from '../common/dwarf/parts';

type Action = {
  id: string;
  name: string;
  text: string;
  category: string;
};

type Data = {
  actions: Action[];
  most_keys: number;
  keys: Record<string, string[]>;
  letters_act: boolean;
};

/** CATEGORY_ defines (code/datums/keybinding/_defines.dm), in the order of the tabs. */
const CATEGORIES: { ids: string[]; name: string }[] = [
  { ids: ['MOVEMENT'], name: 'Moving' },
  { ids: ['CARBON', 'HUMAN'], name: 'Doing' },
  { ids: ['AIM'], name: 'Aiming' },
  { ids: ['COMMUNICATION'], name: 'Talking' },
  { ids: ['EMOTE'], name: 'Emotes' },
  { ids: ['CLIENT', 'MISC'], name: 'The game' },
  { ids: ['ADMIN'], name: 'Admin' },
];

const KEY_NAMES: Record<string, string> = {
  North: 'Up',
  South: 'Down',
  East: 'Right',
  West: 'Left',
  Northwest: 'Home',
  Southwest: 'End',
  Northeast: 'Page Up',
  Southeast: 'Page Down',
  Back: 'Backspace',
  Return: 'Enter',
  Multiply: 'Pad *',
  Add: 'Pad +',
  Subtract: 'Pad -',
  Decimal: 'Pad .',
  Divide: 'Pad /',
};

/** "CtrlShiftNorth" as "Ctrl + Shift + Up". */
export const keyName = (key: string) => {
  const parts: string[] = [];
  let rest = key;
  for (const held of ['Alt', 'Ctrl', 'Shift']) {
    if (rest.startsWith(held)) {
      parts.push(held);
      rest = rest.slice(held.length);
    }
  }
  if (rest) {
    parts.push(KEY_NAMES[rest] || rest.replace(/^Numpad/, 'Pad '));
  }
  return parts.join(' + ');
};

/** What the game asks to know of a key pressed in the window. */
export const pressed = (event: KeyboardEvent) => ({
  // With Shift held, a digit's key reports the sign above the digit.
  key: /^Digit\d$/.test(event.code) ? event.code.slice(5) : event.key,
  alt: event.altKey,
  ctrl: event.ctrlKey,
  shift: event.shiftKey,
  numpad: event.location === 3,
});

const HELD_KEYS = ['Alt', 'Control', 'Shift'];

/** The place a new key goes to: an action, and the key it takes the place of. */
type Waiting = { id: string; instead_of?: string };

export const KeysPage = () => {
  const { act, data } = useBackend<Data>();
  const { actions, keys } = data;
  const [tab, setTab] = useState(0);
  const [search, setSearch] = useState('');
  const [waiting, setWaiting] = useState<Waiting | null>(null);
  const tabs = CATEGORIES.filter(({ ids }) =>
    actions.some((action) => ids.includes(action.category)),
  );
  const shown = actions
    .filter((action) =>
      search
        ? action.name.toLowerCase().includes(search.toLowerCase())
        : tabs[tab]?.ids.includes(action.category),
    )
    .sort((a, b) => a.name.localeCompare(b.name));
  const others = (key: string, id: string) =>
    actions
      .filter((action) => action.id !== id && keys[action.id]?.includes(key))
      .map((action) => action.name);
  const take = (event: KeyboardEvent) => {
    if (waiting) {
      act('bind', { ...waiting, ...pressed(event) });
      setWaiting(null);
    }
  };
  return (
    <>
      {!!waiting && (
        <KeyListener
          onKeyDown={({ event }) => {
            event.preventDefault();
            if (event.key === 'Escape') {
              setWaiting(null);
            } else if (!HELD_KEYS.includes(event.key)) {
              take(event);
            }
          }}
          onKeyUp={({ event }) => {
            // Alt, Ctrl or Shift by itself
            if (HELD_KEYS.includes(event.key)) {
              event.preventDefault();
              take(event);
            }
          }}
        />
      )}
      <Section>
        <Box className="Line">
          <Box className="Line__main">
            <Box className="Line__name">Letters you type in the game</Box>
          </Box>
          <Box className="Line__buttons">
            <Button
              selected={data.letters_act}
              onClick={() => !data.letters_act && act('letters_act')}
            >
              Move and act
            </Button>
            <Button
              selected={!data.letters_act}
              onClick={() => !!data.letters_act && act('letters_act')}
            >
              Go to the command line
            </Button>
          </Box>
        </Box>
        <Box className="Line">
          <Box className="Line__main">
            <Input
              fluid
              placeholder="Search every action"
              value={search}
              onChange={setSearch}
            />
          </Box>
          <Box className="Line__buttons">
            <Button.Confirm
              icon="undo"
              confirmContent="Really change every key back?"
              onClick={() => act('usual_keys')}
            >
              Back to the usual keys
            </Button.Confirm>
          </Box>
        </Box>
      </Section>
      <Section>
        {!search && (
          <Tabs>
            {tabs.map(({ name }, i) => (
              <Tabs.Tab
                key={name}
                selected={i === tab}
                onClick={() => setTab(i)}
              >
                {name}
              </Tabs.Tab>
            ))}
          </Tabs>
        )}
        {shown.map(({ id, name, text }) => {
          const own = keys[id] || [];
          const adding = waiting?.id === id && !waiting.instead_of;
          return (
            <Box key={id} className="Line">
              <Box className="Line__main">
                <Box className="Line__name">{name}</Box>
                {!!text && <Box className="Line__text">{text}</Box>}
              </Box>
              <Box className="Line__buttons">
                {own.map((key) => {
                  const also = others(key, id);
                  const changing =
                    waiting?.id === id && waiting.instead_of === key;
                  return (
                    <span key={key} className="Key">
                      <Button
                        selected={changing}
                        tooltip={
                          also.length ? `Also does: ${also.join(', ')}` : ''
                        }
                        onClick={() =>
                          setWaiting(changing ? null : { id, instead_of: key })
                        }
                      >
                        {changing ? 'Press a key' : keyName(key)}
                        {!!also.length && !changing && (
                          <Icon name="exclamation-triangle" ml={0.5} mr={0} />
                        )}
                      </Button>
                      <Button
                        icon="times"
                        tooltip="Take this key away"
                        onClick={() => act('unbind', { id, key })}
                      />
                    </span>
                  );
                })}
                {own.length < data.most_keys && (
                  <Button
                    icon={adding ? undefined : 'plus'}
                    selected={adding}
                    tooltip={adding ? 'Esc leaves it as it is' : 'Add a key'}
                    onClick={() => setWaiting(adding ? null : { id })}
                  >
                    {adding ? 'Press a key' : !own.length && 'No key'}
                  </Button>
                )}
              </Box>
            </Box>
          );
        })}
        {!shown.length && <Nothing>No action by that name.</Nothing>}
      </Section>
    </>
  );
};
