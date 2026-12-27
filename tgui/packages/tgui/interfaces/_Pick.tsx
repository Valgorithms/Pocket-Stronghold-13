import { useState } from 'react';
import { Box, Icon, Input, KeyListener } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Picture } from './common/dwarf/Catalogue';
import { Nothing, sentence } from './common/dwarf/parts';

type Choice = {
  name: string;
  text: string | null;
  picture: string | null;
  icon: string | null;
};

type Data = {
  question: string;
  lines: Choice[];
};

/** Up to so many choices each have a number key. With more there is a search line instead. */
const KEYS = 9;

/** How high the window opens: as high as its choices are, within reason. */
export const heightFor = (choices: number) =>
  Math.min(94 + Math.max(choices, 1) * 52, 600);

/** One question with a few answers, each with a picture, a name and a line about it. */
export const _Pick = () => {
  const { act, data } = useBackend<Data>();
  const { question, lines = [] } = data;
  const [search, setSearch] = useState('');
  const few = lines.length <= KEYS;
  const pick = (i: number) => act('pick', { number: i + 1 });
  const shown = lines
    .map((line, i) => ({ ...line, i }))
    .filter(
      ({ name, text }) =>
        few ||
        `${name} ${text || ''}`.toLowerCase().includes(search.toLowerCase()),
    );
  return (
    <Window theme="dwarf" width={440} height={heightFor(lines.length)}>
      <Window.Content scrollable>
        {!!few && (
          <KeyListener
            onKeyDown={({ event }) => {
              const i = Number(event.key) - 1;
              if (!event.repeat && lines[i]) {
                event.preventDefault();
                pick(i);
              }
            }}
          />
        )}
        <Box className="Question">{question}</Box>
        {!few && (
          <Input
            fluid
            autoFocus
            mb={1}
            placeholder="Search"
            value={search}
            onChange={setSearch}
          />
        )}
        {shown.map(({ name, text, picture, icon, i }) => (
          <button
            key={i}
            type="button"
            className="Pick Answer"
            onClick={() => pick(i)}
          >
            {picture ? (
              <Picture className="Answer__picture" data={picture} />
            ) : (
              !!icon && (
                <span className="Answer__picture">
                  <Icon name={icon} />
                </span>
              )
            )}
            <span className="Answer__main">
              <span className="Pick__name">{sentence(name)}</span>
              {!!text && <span className="Pick__text">{text}</span>}
            </span>
            {!!few && <span className="Answer__key">{i + 1}</span>}
          </button>
        ))}
        {!shown.length && <Nothing>Nothing by that name.</Nothing>}
      </Window.Content>
    </Window>
  );
};
