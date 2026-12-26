import { useState } from 'react';
import {
  Box,
  Button,
  NoticeBox,
  Section,
  Stack,
  Table,
  Tabs,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Quest = {
  id: string;
  text: string;
  state: string;
  coin: number;
  missing: BooleanLike;
};

type Good = {
  id: string;
  name: string;
  category: string;
  price: number;
};

type Data = {
  name: string;
  role: string;
  greeting: string;
  coin: number;
  rumours: string[];
  quests: Quest[];
  goods: Good[];
  letters?: number;
  held?: string | null;
  held_price?: number;
  companion: BooleanLike;
  waiting: BooleanLike;
  hire: number | null;
};

const QuestRow = (props: { quest: Quest }) => {
  const { act } = useBackend<Data>();
  const { quest } = props;
  return (
    <Stack mb={1}>
      <Stack.Item grow>
        {quest.text}
        <Box color="label">
          Pays {quest.coin} coins.
          {!!quest.missing && ' Bring it here to be paid.'}
        </Box>
      </Stack.Item>
      <Stack.Item>
        {quest.state === 'offered' && (
          <Button
            icon="handshake"
            onClick={() => act('accept', { id: quest.id })}
          >
            Take it on
          </Button>
        )}
        {quest.state === 'open' && <Box color="average">Taken</Box>}
        {quest.state === 'done' && (
          <Button
            icon="coins"
            color="good"
            disabled={!!quest.missing}
            onClick={() => act('report', { id: quest.id })}
          >
            It is done
          </Button>
        )}
      </Stack.Item>
    </Stack>
  );
};

const Trade = () => {
  const { act, data } = useBackend<Data>();
  const categories = Array.from(new Set(data.goods.map((g) => g.category)));
  const [category, setCategory] = useState(categories[0]);
  return (
    <Section title={`Trade (the party has ${data.coin} coins)`}>
      <Stack mb={1} align="center">
        <Stack.Item grow>
          {data.held
            ? `In your hand: ${data.held}.`
            : 'Hold something in your hand to sell it.'}
        </Stack.Item>
        <Stack.Item>
          <Button
            icon="coins"
            disabled={!data.held_price}
            onClick={() => act('sell')}
          >
            {data.held_price
              ? `Sell for ${data.held_price}`
              : data.held
                ? 'Worth nothing here'
                : 'Sell'}
          </Button>
        </Stack.Item>
      </Stack>
      <Tabs>
        {categories.map((name) => (
          <Tabs.Tab
            key={name}
            selected={category === name}
            onClick={() => setCategory(name)}
          >
            {name}
          </Tabs.Tab>
        ))}
      </Tabs>
      <Table>
        {data.goods
          .filter((good) => good.category === category)
          .map((good) => (
            <Table.Row key={good.id} className="candystripe">
              <Table.Cell>{good.name}</Table.Cell>
              <Table.Cell collapsing textAlign="right">
                {good.price} coins
              </Table.Cell>
              <Table.Cell collapsing>
                <Button
                  disabled={data.coin < good.price}
                  onClick={() => act('buy', { id: good.id })}
                >
                  Buy
                </Button>
              </Table.Cell>
            </Table.Row>
          ))}
      </Table>
    </Section>
  );
};

export const _AdventureTalk = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Window theme="dwarf" width={480} height={560}>
      <Window.Content scrollable>
        <Section title={`${data.name}, ${data.role}`}>
          <Box italic>&quot;{data.greeting}&quot;</Box>
          {!!data.companion && (
            <Button mt={1} onClick={() => act('wait')}>
              {data.waiting ? 'Come with us' : 'Wait here'}
            </Button>
          )}
          {data.hire !== null && (
            <Button
              mt={1}
              icon="user-plus"
              disabled={data.coin < data.hire}
              tooltip={`The party has ${data.coin} coins`}
              onClick={() => act('hire')}
            >
              Come with us{data.hire > 0 && ` (${data.hire} coins)`}
            </Button>
          )}
        </Section>
        {!!data.letters && (
          <NoticeBox info>
            <Stack align="center">
              <Stack.Item grow>You carry a letter for {data.name}.</Stack.Item>
              <Stack.Item>
                <Button icon="envelope" onClick={() => act('letters')}>
                  Hand it over
                </Button>
              </Stack.Item>
            </Stack>
          </NoticeBox>
        )}
        {data.quests.length > 0 && (
          <Section title="Work for the party">
            {data.quests.map((quest) => (
              <QuestRow key={quest.id} quest={quest} />
            ))}
          </Section>
        )}
        {data.goods.length > 0 && <Trade />}
        {data.rumours.length > 0 && (
          <Section title="What people tell">
            {data.rumours.map((rumour) => (
              <Box key={rumour} mb={0.5}>
                {rumour}
              </Box>
            ))}
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
