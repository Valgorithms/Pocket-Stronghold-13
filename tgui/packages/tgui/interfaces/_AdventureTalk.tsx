import { useState } from 'react';
import { Box, Button, NoticeBox, Section, Tabs } from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Good } from './common/dwarf/Goods';
import { amount, Chip, Line, plural, sentence } from './common/dwarf/parts';

type Quest = {
  id: string;
  text: string;
  state: string;
  coin: number;
  note: string | null;
  missing: BooleanLike;
};

type Ware = {
  id: string;
  name: string;
  category: string;
  price: number;
  picture: string;
};

type Data = {
  name: string;
  role: string;
  greeting: string;
  coin: number;
  rumours: string[];
  quests: Quest[];
  goods?: Ware[];
  letters?: number;
  held?: string | null;
  held_price?: number;
  companion: BooleanLike;
  waiting: BooleanLike;
  hire: number | null;
};

const QuestLine = (props: { quest: Quest }) => {
  const { act } = useBackend<Data>();
  const { quest } = props;
  return (
    <Line
      icon="scroll"
      name={quest.text}
      text={`Pays ${plural(quest.coin, 'coin')}.${quest.missing ? ' Bring it here to be paid.' : ''}${quest.note ? ` ${quest.note}` : ''}`}
      buttons={
        quest.state === 'offered' ? (
          <Button
            icon="handshake"
            onClick={() => act('accept', { id: quest.id })}
          >
            Take it on
          </Button>
        ) : quest.state === 'done' ? (
          <Button
            icon="coins"
            color="good"
            disabled={!!quest.missing}
            onClick={() => act('report', { id: quest.id })}
          >
            It is done
          </Button>
        ) : (
          <Chip tone="quiet">taken</Chip>
        )
      }
    />
  );
};

const Trade = () => {
  const { act, data } = useBackend<Data>();
  const { goods = [], held, held_price, coin } = data;
  const categories = Array.from(new Set(goods.map((ware) => ware.category)));
  const [opened, setOpened] = useState(categories[0]);
  const category = categories.includes(opened) ? opened : categories[0];
  return (
    <Section title="Trade" buttons={<Chip>purse: {amount(coin)} coins</Chip>}>
      <Line
        icon="hand-holding"
        name={
          held
            ? `In your hand: ${held}`
            : 'Hold something in your hand to sell it'
        }
        buttons={
          !!held && (
            <Button
              icon="coins"
              disabled={!held_price}
              onClick={() => act('sell')}
            >
              {held_price ? `Sell for ${held_price}` : 'Worth nothing here'}
            </Button>
          )
        }
      />
      {categories.length > 1 && (
        <Tabs>
          {categories.map((name) => (
            <Tabs.Tab
              key={name}
              selected={category === name}
              onClick={() => setOpened(name)}
            >
              {name}
            </Tabs.Tab>
          ))}
        </Tabs>
      )}
      {goods
        .filter((ware) => ware.category === category)
        .map((ware) => (
          <Good
            key={ware.id}
            picture={ware.picture}
            name={ware.name}
            buttons={
              <Button
                disabled={coin < ware.price}
                tooltip={
                  coin < ware.price ? 'Your purse is too light' : undefined
                }
                onClick={() => act('buy', { id: ware.id })}
              >
                Buy for {ware.price}
              </Button>
            }
          />
        ))}
    </Section>
  );
};

/** Somebody met on an adventure: what they say, want, sell and know. */
export const _AdventureTalk = () => {
  const { act, data } = useBackend<Data>();
  const { quests = [], goods = [], rumours = [], hire = null } = data;
  return (
    <Window theme="dwarf" width={540} height={620}>
      <Window.Content scrollable>
        <Box className="Talk">
          <Box className="Talk__name">{data.name}</Box>
          <Box className="Talk__role">{sentence(data.role)}</Box>
          <Box className="Talk__words">“{data.greeting}”</Box>
          {!!data.companion && (
            <Button
              icon={data.waiting ? 'walking' : 'hand-paper'}
              onClick={() => act('wait')}
            >
              {data.waiting ? 'Come with us' : 'Wait here'}
            </Button>
          )}
          {hire !== null && (
            <Button
              icon="user-plus"
              disabled={data.coin < hire}
              tooltip={`The purse holds ${plural(data.coin, 'coin')}`}
              onClick={() => act('hire')}
            >
              Come with us{hire > 0 && ` (${plural(hire, 'coin')})`}
            </Button>
          )}
        </Box>
        {!!data.letters && (
          <NoticeBox info>
            <Box className="Notice">
              <Box className="Notice__text">
                You carry a letter for {data.name}.
              </Box>
              <Button icon="envelope" onClick={() => act('letters')}>
                Hand it over
              </Button>
            </Box>
          </NoticeBox>
        )}
        {quests.length > 0 && (
          <Section title="Work for the party">
            {quests.map((quest) => (
              <QuestLine key={quest.id} quest={quest} />
            ))}
          </Section>
        )}
        {goods.length > 0 && <Trade />}
        {rumours.length > 0 && (
          <Section title="What people tell">
            {rumours.map((rumour) => (
              <Line key={rumour} icon="comment" name={rumour} />
            ))}
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
