import { useState } from 'react';
import { Box, Button, Input, Section } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Nothing } from './common/dwarf/parts';

type Emote = { key: string; name: string; group: string };

const GROUPS = ['Body', 'Face', 'Voice', 'Rest'];

/** Every gesture your body can make, by what it moves. */
export const _EmoteMenu = () => {
  const { act, data } = useBackend<{ emotes: Emote[] }>();
  const [search, setSearch] = useState('');
  const emotes = (data.emotes || [])
    .filter(({ name }) => name.toLowerCase().includes(search.toLowerCase()))
    .sort((a, b) => a.name.localeCompare(b.name));
  return (
    <Window theme="dwarf" width={560} height={560}>
      <Window.Content scrollable>
        <Input
          fluid
          autoFocus
          mb={1}
          placeholder="Search by name"
          value={search}
          onChange={setSearch}
        />
        {!emotes.length && <Nothing>Nothing by that name.</Nothing>}
        {GROUPS.map((group) => {
          const shown = emotes.filter((emote) => emote.group === group);
          return (
            !!shown.length && (
              <Section key={group} title={group}>
                <Box className="Gestures">
                  {shown.map((emote) => (
                    <Button
                      key={emote.key}
                      onClick={() => act('emote', { key: emote.key })}
                    >
                      {emote.name}
                    </Button>
                  ))}
                </Box>
              </Section>
            )
          );
        })}
      </Window.Content>
    </Window>
  );
};
