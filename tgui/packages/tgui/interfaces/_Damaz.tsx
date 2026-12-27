import { useState } from 'react';
import { Box, Button, Section, TextArea } from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Nothing } from './common/dwarf/parts';

type Data = {
  king: BooleanLike;
  admin: BooleanLike;
  most: number;
  entries: { content: string; author: string; fortress: string }[];
};

const Writing = () => {
  const { act, data } = useBackend<Data>();
  const [text, setText] = useState('');
  return (
    <Section title="A new grudge">
      <TextArea
        fluid
        height="6rem"
        maxLength={data.most}
        placeholder="Who wronged the dwarves, and how?"
        value={text}
        onChange={setText}
      />
      <Button
        className="Button--big"
        mt={1}
        icon="feather-alt"
        disabled={!text.trim()}
        onClick={() => {
          act('add_entry', { text });
          setText('');
        }}
      >
        Write it down
      </Button>
    </Section>
  );
};

/** The book of grudges. The king writes, everybody reads. */
export const _Damaz = () => {
  const { act, data } = useBackend<Data>();
  const { king, admin, entries = [] } = data;
  return (
    <Window theme="dwarf" width={600} height={660}>
      <Window.Content scrollable>
        {!!king && <Writing />}
        <Section title="Grudges">
          {!entries.length && (
            <Nothing>
              The pages are empty. Only the king may write in this book.
            </Nothing>
          )}
          {entries
            .map((entry, index) => (
              <Box key={index} className="Grudge">
                <Box className="Grudge__text">{entry.content}</Box>
                <Box className="Grudge__by">
                  {entry.author} of {entry.fortress}
                  {!!admin && (
                    <Button.Confirm
                      ml={1}
                      icon="trash"
                      tooltip="Strike it out"
                      onClick={() => act('remove_entry', { entry: index })}
                    />
                  )}
                </Box>
              </Box>
            ))
            .reverse()}
        </Section>
      </Window.Content>
    </Window>
  );
};
