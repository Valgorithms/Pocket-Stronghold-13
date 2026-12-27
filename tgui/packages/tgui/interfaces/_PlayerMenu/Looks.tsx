import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  NoticeBox,
  NumberInput,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Nothing } from '../common/dwarf/parts';
import { brightness, Colours, wholeColour } from './Colours';
import { Portrait } from './Portrait';

type Style = { name: string; picture: string };

type Colour = { id: string; colour: string };

type Hair = {
  style: string;
  colour: string;
  pattern: string;
  second: string;
};

type Data = {
  tones: Colour[];
  tunics: Colour[];
  peoples: { id: string; name: string }[];
  youngest: number;
  oldest: number;
  longest_name: number;
  hair_styles: Style[];
  beard_styles: Style[];
  hair_patterns: string[];
  beard_patterns: string[];
  slots: string[];
  slot: number;
  banned: boolean;
  real_name: string;
  new_name: boolean;
  people: string;
  gender: string;
  body: string | null;
  age: number;
  tone: string | null;
  eyes: string | null;
  tunic: string;
  hair: Hair | null;
  beard: Hair | null;
};

// The save file keeps one digit for each part of a colour.
const own = (...colours: string[]) =>
  colours.map((colour) => ({ id: `#${colour}`, colour: `#${colour}` }));

const HAIR_COLOURS = own(
  '211',
  '321',
  '532',
  '743',
  '831',
  'b42',
  'c72',
  'a84',
  'db6',
  'eda',
  '888',
  'eee',
);

const EYE_COLOURS = own(
  '321',
  '642',
  '963',
  'c82',
  '586',
  '363',
  '47a',
  '8bd',
  '888',
  '74a',
);

/** "Beard (Dwarf)" as "Dwarf", "Moustache (Walrus)" as "Walrus moustache". */
export const beardName = (name: string) => {
  const [, kind, which] = name.match(/^(\w+) \((.+)\)$/) || [];
  if (!which) {
    return name;
  }
  return kind === 'Beard' ? which : `${which} ${kind.toLowerCase()}`;
};

const GENDERS = [
  { id: 'male', name: 'Man' },
  { id: 'female', name: 'Woman' },
  { id: 'plural', name: 'Neither' },
];

const Who = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Section title="Who">
      <LabeledList>
        <LabeledList.Item
          label="Name"
          buttons={
            <Button
              icon="dice"
              tooltip="A name by chance"
              onClick={() => act('random_name')}
            />
          }
        >
          <Input
            key={data.real_name}
            fluid
            maxLength={data.longest_name}
            value={data.real_name}
            onBlur={(name) => name !== data.real_name && act('name', { name })}
          />
        </LabeledList.Item>
        <LabeledList.Item label="">
          <Button.Checkbox
            checked={data.new_name}
            onClick={() => act('new_name')}
          >
            Another name every round
          </Button.Checkbox>
        </LabeledList.Item>
        {data.peoples.length > 1 && (
          <LabeledList.Item label="People">
            {data.peoples.map(({ id, name }) => (
              <Button
                key={id}
                selected={id === data.people}
                onClick={() => act('people', { id })}
              >
                {name}
              </Button>
            ))}
          </LabeledList.Item>
        )}
        <LabeledList.Item label="Gender">
          {GENDERS.map(({ id, name }) => (
            <Button
              key={id}
              selected={
                id === data.gender ||
                (id === 'plural' && data.gender === 'neuter')
              }
              onClick={() => act('gender', { id })}
            >
              {name}
            </Button>
          ))}
        </LabeledList.Item>
        {!!data.body && (
          <LabeledList.Item label="Body">
            {GENDERS.slice(0, 2).map(({ id, name }) => (
              <Button
                key={id}
                selected={id === data.body}
                onClick={() => act('body', { id })}
              >
                {name}
              </Button>
            ))}
          </LabeledList.Item>
        )}
        <LabeledList.Item label="Age">
          <NumberInput
            width="5rem"
            minValue={data.youngest}
            maxValue={data.oldest}
            step={1}
            value={data.age}
            onChange={(age) => act('age', { age })}
          />
        </LabeledList.Item>
      </LabeledList>
    </Section>
  );
};

const Body = () => {
  const { act, data } = useBackend<Data>();
  const tones = data.tones
    .slice()
    .sort((a, b) => brightness(b.colour) - brightness(a.colour));
  return (
    <Section title="Skin, eyes and tunic">
      <LabeledList>
        {!!data.tone && (
          <LabeledList.Item label="Skin" verticalAlign="middle">
            <Colours
              colours={tones}
              chosen={data.tone}
              onPick={(id) => act('tone', { id })}
            />
          </LabeledList.Item>
        )}
        {!!data.eyes && (
          <LabeledList.Item label="Eyes" verticalAlign="middle">
            <Colours
              colours={EYE_COLOURS}
              chosen={data.eyes}
              onPick={(id) => act('eyes', { colour: wholeColour(id) })}
              onOther={(colour) => act('eyes', { colour })}
            />
          </LabeledList.Item>
        )}
        <LabeledList.Item label="Tunic" verticalAlign="middle">
          <Colours
            colours={data.tunics}
            chosen={data.tunic}
            onPick={(id) => act('tunic', { id })}
          />
        </LabeledList.Item>
      </LabeledList>
    </Section>
  );
};

/** One of the two: the hair on the head or the beard. */
const HairTab = (props: {
  action: 'hair' | 'beard';
  hair: Hair;
  styles: Style[];
  patterns: string[];
}) => {
  const { act } = useBackend<Data>();
  const { action, hair, styles, patterns } = props;
  const [search, setSearch] = useState('');
  const found = styles.filter(({ name }) =>
    name.toLowerCase().includes(search.toLowerCase()),
  );
  return (
    <>
      <LabeledList>
        <LabeledList.Item
          label="Colour"
          verticalAlign="middle"
          buttons={
            action === 'beard' && (
              <Button onClick={() => act('beard', { as_hair: true })}>
                As the hair
              </Button>
            )
          }
        >
          <Colours
            colours={HAIR_COLOURS}
            chosen={hair.colour}
            onPick={(id) => act(action, { colour: wholeColour(id) })}
            onOther={(colour) => act(action, { colour })}
          />
        </LabeledList.Item>
        <LabeledList.Item label="Second colour" verticalAlign="middle">
          <Box className="Form">
            <Dropdown
              width="14rem"
              selected={hair.pattern}
              options={patterns}
              onSelected={(pattern: string) => act(action, { pattern })}
            />
            {hair.pattern !== 'None' && (
              <Colours
                colours={HAIR_COLOURS}
                chosen={hair.second}
                onPick={(id) => act(action, { second: wholeColour(id) })}
                onOther={(second) => act(action, { second })}
              />
            )}
          </Box>
        </LabeledList.Item>
      </LabeledList>
      <Input
        fluid
        mt={1}
        placeholder="Search by name"
        value={search}
        onChange={setSearch}
      />
      <Box className="Heads">
        {found.map(({ name, picture }) => (
          <button
            key={name}
            type="button"
            className={`Heads__one${name === hair.style ? ' Heads__one--chosen' : ''}`}
            onClick={() => act(action, { style: name })}
          >
            <span className="Heads__picture">
              <span className={picture} />
            </span>
            <span className="Heads__name">
              {action === 'beard' ? beardName(name) : name}
            </span>
          </button>
        ))}
        {!found.length && <Nothing>No style by that name.</Nothing>}
      </Box>
    </>
  );
};

const HairAndBeard = () => {
  const { data } = useBackend<Data>();
  const [tab, setTab] = useState<'hair' | 'beard'>('hair');
  const { hair, beard } = data;
  if (!hair && !beard) {
    return null;
  }
  const shown = (tab === 'hair' && hair) || !beard ? 'hair' : 'beard';
  return (
    <Section>
      <Tabs>
        {!!hair && (
          <Tabs.Tab selected={shown === 'hair'} onClick={() => setTab('hair')}>
            Hair
          </Tabs.Tab>
        )}
        {!!beard && (
          <Tabs.Tab
            selected={shown === 'beard'}
            onClick={() => setTab('beard')}
          >
            Beard
          </Tabs.Tab>
        )}
      </Tabs>
      <HairTab
        key={shown}
        action={shown}
        hair={(shown === 'hair' ? hair : beard)!}
        styles={shown === 'hair' ? data.hair_styles : data.beard_styles}
        patterns={shown === 'hair' ? data.hair_patterns : data.beard_patterns}
      />
    </Section>
  );
};

export const LooksPage = () => {
  const { act, data } = useBackend<Data>();
  return (
    <>
      {!!data.banned && (
        <NoticeBox danger>
          You are banned from choosing your looks. Your name and looks will be
          picked by chance.
        </NoticeBox>
      )}
      <Box className="Looks">
        <Box className="Looks__side">
          <Portrait />
          <Button
            fluid
            icon="dice"
            textAlign="center"
            onClick={() => act('random_looks')}
          >
            Looks by chance
          </Button>
          <Box className="Looks__slots">
            {data.slots.map((name, i) => (
              <button
                key={i}
                type="button"
                className={`Pick${i + 1 === data.slot ? ' Pick--chosen' : ''}`}
                onClick={() => act('slot', { slot: i + 1 })}
              >
                <span className="Pick__name">{name || 'New dwarf'}</span>
                {!name && (
                  <span className="Pick__text">Nobody is here yet</span>
                )}
              </button>
            ))}
          </Box>
        </Box>
        <Box className="Looks__main">
          <Who />
          <Body />
          <HairAndBeard />
        </Box>
      </Box>
    </>
  );
};
