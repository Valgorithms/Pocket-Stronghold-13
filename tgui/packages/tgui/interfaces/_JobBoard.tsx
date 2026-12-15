import { useState } from 'react';
import {
  BlockQuote,
  Box,
  Button,
  Input,
  NoticeBox,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Order = {
  id: string;
  text: string;
  state: string;
  poster: string;
  claimant: string | null;
  can_claim: boolean;
  can_unclaim: boolean;
  can_finish: boolean;
  can_confirm: boolean;
  can_cancel: boolean;
};

type ChronicleEntry = {
  time: string;
  text: string;
};

type Data = {
  orders: Order[];
  can_post: boolean;
  max_length: number;
  title: string;
  population: number;
  wealth: number;
  chronicle: ChronicleEntry[];
};

const STATE_ORDER = ['awaiting check', 'claimed', 'open', 'done'];

const STATE_LABEL = {
  open: 'Open',
  claimed: 'Being done',
  'awaiting check': 'Waiting to be checked',
  done: 'Done',
};

const OrderCard = (props: { order: Order }) => {
  const { act } = useBackend<Data>();
  const { order } = props;
  const done = order.state === 'done';
  return (
    <Section
      title={order.text}
      buttons={
        <>
          {order.can_claim && (
            <Button icon="hand" onClick={() => act('claim', { id: order.id })}>
              Claim
            </Button>
          )}
          {order.can_finish && (
            <Button
              icon="check"
              onClick={() => act('finish', { id: order.id })}
            >
              Mark done
            </Button>
          )}
          {order.can_unclaim && (
            <Button
              icon="undo"
              onClick={() => act('unclaim', { id: order.id })}
            >
              Drop
            </Button>
          )}
          {order.can_confirm && (
            <>
              <Button
                icon="check-double"
                color="good"
                onClick={() => act('confirm', { id: order.id })}
              >
                Check off
              </Button>
              <Button
                icon="times"
                onClick={() => act('reject', { id: order.id })}
              >
                Send back
              </Button>
            </>
          )}
          {order.can_cancel && (
            <Button
              icon="trash"
              color="bad"
              onClick={() => act('cancel', { id: order.id })}
            />
          )}
        </>
      }
    >
      <Box color={done ? 'label' : undefined}>
        Posted by {order.poster}
        {order.claimant && ` - taken by ${order.claimant}`}
      </Box>
    </Section>
  );
};

const Orders = () => {
  const { act, data } = useBackend<Data>();
  const { orders = [], can_post, max_length } = data;
  const [text, setText] = useState('');
  const post = () => {
    if (!text.trim()) {
      return;
    }
    act('post', { text });
    setText('');
  };
  return (
    <>
      {can_post && (
        <Section title="Post an order">
          <Stack>
            <Stack.Item grow>
              <Input
                fluid
                value={text}
                maxLength={max_length}
                placeholder="10 iron bars, smooth the dining hall..."
                onInput={(e, value) => setText(value)}
                onEnter={post}
              />
            </Stack.Item>
            <Stack.Item>
              <Button icon="thumbtack" disabled={!text.trim()} onClick={post}>
                Post
              </Button>
            </Stack.Item>
          </Stack>
        </Section>
      )}
      {orders.length === 0 && <NoticeBox>The board is empty.</NoticeBox>}
      {STATE_ORDER.map((state) => {
        const group = orders.filter((order) => order.state === state);
        if (!group.length) {
          return null;
        }
        return (
          <Section key={state} title={STATE_LABEL[state]}>
            {group.map((order) => (
              <OrderCard key={order.id} order={order} />
            ))}
          </Section>
        );
      })}
    </>
  );
};

const Chronicle = () => {
  const { data } = useBackend<Data>();
  const { chronicle = [] } = data;
  if (!chronicle.length) {
    return <NoticeBox>Nothing has been written down yet.</NoticeBox>;
  }
  return (
    <Section>
      {[...chronicle].reverse().map((entry, i) => (
        <BlockQuote key={i} mb={0.5}>
          <Box inline color="label" mr={1}>
            {entry.time}
          </Box>
          {entry.text}
        </BlockQuote>
      ))}
    </Section>
  );
};

export const _JobBoard = (props) => {
  const { data } = useBackend<Data>();
  const { title, population, wealth } = data;
  const [tab, setTab] = useState(0);
  return (
    <Window theme="dwarf" width={500} height={600}>
      <Window.Content scrollable>
        <Box textAlign="center" mb={1}>
          A {title} of {population} dwarves, worth about {wealth}
        </Box>
        <Tabs>
          <Tabs.Tab selected={tab === 0} onClick={() => setTab(0)}>
            Orders
          </Tabs.Tab>
          <Tabs.Tab selected={tab === 1} onClick={() => setTab(1)}>
            Chronicle
          </Tabs.Tab>
        </Tabs>
        {tab === 0 ? <Orders /> : <Chronicle />}
      </Window.Content>
    </Window>
  );
};
