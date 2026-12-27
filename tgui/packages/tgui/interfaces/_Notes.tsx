import { useState } from 'react';
import { Box, Button, Section, TextArea } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Nothing } from './common/dwarf/parts';

type Data = {
  notes: string[];
  aims: string[];
  /** How long a note can be. */
  most: number;
};

const Write = () => {
  const { act, data } = useBackend<Data>();
  const [text, setText] = useState('');
  const write = () => {
    if (text.trim()) {
      act('add', { text });
      setText('');
    }
  };
  return (
    <Section title="Write something down">
      <TextArea
        fluid
        height="68px"
        maxLength={data.most}
        placeholder="Where the good ore is, who owes you a drink..."
        value={text}
        onChange={setText}
        onEnter={write}
      />
      <Box mt={0.5} textAlign="right">
        <Button icon="feather-alt" disabled={!text.trim()} onClick={write}>
          Write it down
        </Button>
      </Box>
    </Section>
  );
};

/** What somebody wrote down, and what they were told to remember. The newest note is at the top. */
export const _Notes = () => {
  const { act, data } = useBackend<Data>();
  const { notes = [], aims = [] } = data;
  const newest = notes.map((note, i) => ({ note, number: i + 1 })).reverse();
  return (
    <Window theme="dwarf" title="Notes" width={440} height={480}>
      <Window.Content scrollable>
        {!!aims.length && (
          <Section title="What you are after">
            {aims.map((aim, i) => (
              <Box className="Note" key={i}>
                {aim}
              </Box>
            ))}
          </Section>
        )}
        <Write />
        <Section title="Written down">
          {newest.map(({ note, number }) => (
            <Box className="Note" key={`${number} ${note}`}>
              <Box className="Note__text">{note}</Box>
              <Button
                color="transparent"
                icon="times"
                tooltip="Cross it out"
                tooltipPosition="left"
                onClick={() => act('forget', { number, text: note })}
              />
            </Box>
          ))}
          {!notes.length && <Nothing>You have not written anything.</Nothing>}
        </Section>
      </Window.Content>
    </Window>
  );
};
