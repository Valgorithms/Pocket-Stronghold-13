import { useState } from 'react';
import { Box, Button, Section, TextArea } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Colours } from './_PlayerMenu/Colours';
import { sentence } from './common/dwarf/parts';

type Decal = { id: string; name: string; picture: string };

type Data = {
  decals: Decal[];
  most: number;
  text: string;
  left: string;
  right: string;
  colour: string;
};

const PAINTS = [
  '#e9c73e',
  '#f2ead8',
  '#e08a3c',
  '#d2553f',
  '#c77bb8',
  '#6fa3d8',
  '#6bb7a6',
  '#8fbf5a',
  '#a99b86',
].map((colour) => ({ id: colour, colour }));

/** A white picture in the colour of the paint. */
const Painted = (props: { decal?: Decal; colour: string }) =>
  props.decal ? (
    <span
      className="Painted"
      style={{
        backgroundColor: props.colour,
        maskImage: `url(data:image/png;base64,${props.decal.picture})`,
      }}
    />
  ) : (
    <span className="Painted" />
  );

const Decals = (props: {
  title: string;
  chosen: string;
  colour: string;
  onPick: (id: string) => void;
}) => {
  const { decals = [] } = useBackend<Data>().data;
  const { title, chosen, colour, onPick } = props;
  return (
    <Section title={title}>
      <Box className="Decals">
        <Button selected={chosen === 'none'} onClick={() => onPick('none')}>
          Nothing
        </Button>
        {decals.map((decal) => (
          <button
            key={decal.id}
            type="button"
            className={`Decal${decal.id === chosen ? ' Decal--chosen' : ''}`}
            title={sentence(decal.name)}
            onClick={() => onPick(decal.id)}
          >
            <Painted decal={decal} colour={colour} />
          </button>
        ))}
      </Box>
    </Section>
  );
};

/** A sign to carve: its words, two pictures, and the paint in them. */
export const _Sign = () => {
  const { act, data } = useBackend<Data>();
  const { decals = [] } = data;
  const [text, setText] = useState(data.text || '');
  const [left, setLeft] = useState(data.left || 'none');
  const [right, setRight] = useState(data.right || 'none');
  const [colour, setColour] = useState(data.colour || PAINTS[0].id);
  const decal = (id: string) => decals.find((one) => one.id === id);
  return (
    <Window theme="dwarf" width={640} height={620}>
      <Window.Content scrollable>
        <Box className="Board">
          <Box className="Board__decals">
            <Painted decal={decal(left)} colour={colour} />
            <Painted decal={decal(right)} colour={colour} />
          </Box>
          <Box className="Board__text" style={{ color: colour }}>
            {text || 'No words yet'}
          </Box>
        </Box>
        <Section title="Words">
          <TextArea
            fluid
            autoFocus
            height="5rem"
            maxLength={data.most}
            placeholder="What people read when they look at the sign"
            value={text}
            onChange={setText}
          />
        </Section>
        <Section title="Paint">
          <Colours
            colours={PAINTS}
            chosen={colour}
            onPick={setColour}
            onOther={setColour}
          />
        </Section>
        <Decals
          title="Picture on the left"
          chosen={left}
          colour={colour}
          onPick={setLeft}
        />
        <Decals
          title="Picture on the right"
          chosen={right}
          colour={colour}
          onPick={setRight}
        />
        <Button
          fluid
          className="Button--big"
          icon="pencil-alt"
          onClick={() => act('write', { text, left, right, colour })}
        >
          Carve it
        </Button>
      </Window.Content>
    </Window>
  );
};
