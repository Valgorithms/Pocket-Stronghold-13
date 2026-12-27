import { useState } from 'react';
import {
  BlockQuote,
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  NumberInput,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type ConditionReport = {
  text: string;
  met: boolean;
};

type Order = {
  id: string;
  text: string;
  state: string;
  poster: string;
  claimant: string | null;
  kind: string | null;
  amount: number;
  made: number;
  frequency: string;
  frequencyText: string;
  conditions: ConditionReport[];
  conditionsMet: boolean;
  rule: string | null;
  canClaim: boolean;
  canUnclaim: boolean;
  canFinish: boolean;
  canConfirm: boolean;
  canCancel: boolean;
  canEdit: boolean;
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
  kinds: string[];
  comparisons: string[];
  frequencies: string[];
  maxConditions: number;
  repeatingOrders: number;
  maxRepeatingOrders: number;
};

const STATE_ORDER = ['awaiting check', 'claimed', 'open', 'done'];

const STATE_LABEL = {
  open: 'Open',
  claimed: 'Being done',
  'awaiting check': 'Waiting to be checked',
  done: 'Done',
};

const FREQUENCY_LABEL = {
  'one-time': 'Once',
  daily: 'Daily',
  monthly: 'Monthly',
  seasonally: 'Seasonally',
  yearly: 'Yearly',
};

// The rules a repeat order runs under: how often it comes round again, and the
// conditions it waits for. Every condition must hold, as in Dwarf Fortress.
const OrderRules = (props: { order: Order }) => {
  const { act, data } = useBackend<Data>();
  const {
    kinds = [],
    comparisons = [],
    frequencies = [],
    maxConditions = 4,
  } = data;
  const { order } = props;
  const [editing, setEditing] = useState(false);
  const [check, setCheck] = useState('stockpile');
  const [kind, setKind] = useState('food');
  const [comparison, setComparison] = useState('at least');
  const [amount, setAmount] = useState(10);
  const nothingSet = order.frequency === 'one-time' && !order.conditions.length;
  if (nothingSet && !order.canEdit) {
    return null;
  }
  return (
    <Box mt={0.5}>
      <Stack align="center" mb={0.5}>
        {!!order.canEdit && (
          <Stack.Item>
            <Dropdown
              width="9rem"
              selected={FREQUENCY_LABEL[order.frequency] ?? 'Once'}
              options={frequencies.map((value) => ({
                displayText: FREQUENCY_LABEL[value] ?? value,
                value,
              }))}
              onSelected={(value) =>
                act('frequency', { id: order.id, frequency: value })
              }
            />
          </Stack.Item>
        )}
        <Stack.Item grow color="label">
          {order.frequency === 'one-time'
            ? 'Done once'
            : `Comes round again ${order.frequencyText}`}
        </Stack.Item>
        {!!order.canEdit && order.conditions.length < maxConditions && (
          <Stack.Item>
            <Button
              icon={editing ? 'chevron-up' : 'plus'}
              onClick={() => setEditing(!editing)}
            >
              Condition
            </Button>
          </Stack.Item>
        )}
      </Stack>
      {order.conditions.map((condition, index) => (
        <Stack key={index} align="center">
          <Stack.Item color={condition.met ? 'good' : 'bad'}>
            {condition.met ? 'Met' : 'Not met'}
          </Stack.Item>
          <Stack.Item grow>{condition.text}</Stack.Item>
          {!!order.canEdit && (
            <Stack.Item>
              <Button
                icon="times"
                color="transparent"
                onClick={() =>
                  act('remove_condition', { id: order.id, index: index + 1 })
                }
              />
            </Stack.Item>
          )}
        </Stack>
      ))}
      {editing && (
        <Stack align="center" mt={0.5}>
          <Stack.Item>
            <Dropdown
              width="8rem"
              selected={check === 'stockpile' ? 'In stockpiles' : 'Loose'}
              options={[
                { displayText: 'In stockpiles', value: 'stockpile' },
                { displayText: 'Loose', value: 'anywhere' },
              ]}
              onSelected={setCheck}
            />
          </Stack.Item>
          <Stack.Item>
            <Dropdown
              width="8rem"
              selected={comparison}
              options={comparisons.map((value) => ({
                displayText: value,
                value,
              }))}
              onSelected={setComparison}
            />
          </Stack.Item>
          <Stack.Item>
            <NumberInput
              value={amount}
              minValue={0}
              maxValue={999}
              onChange={setAmount}
            />
          </Stack.Item>
          <Stack.Item grow>
            <Dropdown
              width="10rem"
              selected={kind}
              options={kinds.map((value) => ({
                displayText: value,
                value,
              }))}
              onSelected={setKind}
            />
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="check"
              color="good"
              onClick={() => {
                act('add_condition', {
                  id: order.id,
                  check,
                  kind,
                  comparison,
                  amount,
                });
                setEditing(false);
              }}
            >
              Add
            </Button>
          </Stack.Item>
        </Stack>
      )}
    </Box>
  );
};

const OrderCard = (props: { order: Order }) => {
  const { act } = useBackend<Data>();
  const { order } = props;
  const done = order.state === 'done';
  const waiting = !order.conditionsMet && !done;
  return (
    <Section
      title={order.text}
      buttons={
        <>
          {!!order.canClaim && (
            <Button icon="hand-paper" onClick={() => act('claim', { id: order.id })}>
              Claim
            </Button>
          )}
          {!!order.canFinish && (
            <Button
              icon="check"
              onClick={() => act('finish', { id: order.id })}
            >
              Mark done
            </Button>
          )}
          {!!order.canUnclaim && (
            <Button
              icon="undo"
              onClick={() => act('unclaim', { id: order.id })}
            >
              Drop
            </Button>
          )}
          {!!order.canConfirm && (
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
          {!!order.canCancel && (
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
        {order.kind === 'make' && ` - ${order.made} of ${order.amount} made`}
      </Box>
      {waiting && (
        <Box color="bad">Waiting: the fortress does not need this yet.</Box>
      )}
      <OrderRules order={order} />
    </Section>
  );
};

const Orders = () => {
  const { act, data } = useBackend<Data>();
  const {
    orders = [],
    can_post,
    max_length,
    repeatingOrders = 0,
    maxRepeatingOrders = 0,
  } = data;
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
      {!!can_post && (
        <Section title="Post an order">
          <Stack>
            <Stack.Item grow>
              <Input
                fluid
                value={text}
                maxLength={max_length}
                placeholder="10 iron bars, smooth the dining hall..."
                onChange={(value) => setText(value)}
                onEnter={post}
              />
            </Stack.Item>
            <Stack.Item>
              <Button icon="thumbtack" disabled={!text.trim()} onClick={post}>
                Post
              </Button>
            </Stack.Item>
          </Stack>
          <Box color="label" mt={0.5}>
            {repeatingOrders} of {maxRepeatingOrders} repeat orders in use. A
            repeat order comes round again once it is done.
          </Box>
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
    <Window theme="dwarf" width={560} height={640}>
      <Window.Content scrollable>
        <Box textAlign="center" mb={1}>
          {/^[aeiou]/i.test(title) ? 'An' : 'A'} {title} of {population}{' '}
          dwarves, worth about {wealth}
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
