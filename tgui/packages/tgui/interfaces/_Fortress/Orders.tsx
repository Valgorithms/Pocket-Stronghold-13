import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Icon,
  Input,
  NumberInput,
  Section,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Meter, Nothing, sentence } from '../common/dwarf/parts';

type Condition = {
  text: string;
  met: boolean;
};

export type Order = {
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
  conditions: Condition[];
  conditionsMet: boolean;
  rule: string | null;
  canClaim: boolean;
  canUnclaim: boolean;
  canFinish: boolean;
  canConfirm: boolean;
  canCancel: boolean;
  canEdit: boolean;
};

export type OrdersData = {
  orders: Order[];
  can_post: boolean;
  max_length: number;
  kinds: string[];
  comparisons: string[];
  frequencies: string[];
  maxConditions: number;
  repeatingOrders: number;
  maxRepeatingOrders: number;
  /** Everything a workshop can be asked for. The job board does not send it. */
  makes?: string[];
  max_make?: number;
  clothes: Clothes;
};

/** Whether the fortress keeps its dwarves in clothes, and how many need some. */
type Clothes = {
  keep: boolean;
  can_set: boolean;
  tunics: number;
  boots: number;
  table: boolean;
};

const STATES = [
  { id: 'awaiting check', title: 'Waiting to be checked' },
  { id: 'claimed', title: 'Being done' },
  { id: 'open', title: 'Open' },
  { id: 'done', title: 'Done' },
];

const FREQUENCY: Record<string, string> = {
  'one-time': 'Once',
  daily: 'Every day',
  monthly: 'Every month',
  seasonally: 'Every season',
  yearly: 'Every year',
};

const asOptions = (values: string[]) =>
  values.map((value) => ({ displayText: sentence(value), value }));

/** How often an order comes round again, and what it waits for. */
const Rules = (props: { order: Order }) => {
  const { act, data } = useBackend<OrdersData>();
  const {
    kinds = [],
    comparisons = [],
    frequencies = [],
    maxConditions = 4,
    repeatingOrders = 0,
    maxRepeatingOrders = 0,
  } = data;
  const { order } = props;
  const [check, setCheck] = useState('stockpile');
  const [kind, setKind] = useState('food');
  const [comparison, setComparison] = useState('at least');
  const [count, setCount] = useState(10);
  return (
    <Box className="Fold">
      <Box className="Form">
        <Box>Do it</Box>
        <Dropdown
          width="9rem"
          selected={FREQUENCY[order.frequency] || order.frequency}
          options={frequencies.map((value) => ({
            displayText: FREQUENCY[value] || value,
            value,
          }))}
          onSelected={(frequency) =>
            act('frequency', { id: order.id, frequency })
          }
        />
        <Box className="Form__grow" color="label">
          {repeatingOrders} of {maxRepeatingOrders} repeating orders used
        </Box>
      </Box>
      {order.conditions.length < maxConditions && (
        <Box className="Form" mt={1}>
          <Box>Wait for</Box>
          <Dropdown
            width="8rem"
            selected={sentence(comparison)}
            options={asOptions(comparisons)}
            onSelected={setComparison}
          />
          <NumberInput
            value={count}
            minValue={0}
            maxValue={999}
            step={1}
            onChange={setCount}
          />
          <Dropdown
            width="11rem"
            selected={sentence(kind)}
            options={asOptions(kinds)}
            onSelected={setKind}
          />
          <Dropdown
            width="9rem"
            selected={check === 'stockpile' ? 'In stockpiles' : 'Lying about'}
            options={[
              { displayText: 'In stockpiles', value: 'stockpile' },
              { displayText: 'Lying about', value: 'anywhere' },
            ]}
            onSelected={setCheck}
          />
          <Button
            icon="plus"
            onClick={() =>
              act('add_condition', {
                id: order.id,
                check,
                kind,
                comparison,
                amount: count,
              })
            }
          >
            Add
          </Button>
        </Box>
      )}
    </Box>
  );
};

const OrderLine = (props: { order: Order }) => {
  const { act } = useBackend<OrdersData>();
  const { order } = props;
  const [open, setOpen] = useState(false);
  const done = order.state === 'done';
  const button = (
    action: string,
    icon: string,
    words: string,
    color?: string,
  ) => (
    <Button
      icon={icon}
      color={color}
      onClick={() => act(action, { id: order.id })}
    >
      {words}
    </Button>
  );
  return (
    <Line
      name={
        <>
          {order.text}
          {order.frequency !== 'one-time' && (
            <Chip>{(FREQUENCY[order.frequency] || '').toLowerCase()}</Chip>
          )}
          {!done && !order.conditionsMet && <Chip>waiting</Chip>}
        </>
      }
      text={`From ${order.poster}${order.claimant ? `, ${done ? 'done' : 'taken'} by ${order.claimant}` : ''}`}
      buttons={
        <>
          {!!order.canClaim && button('claim', 'hand-paper', 'Claim')}
          {!!order.canFinish && button('finish', 'check', 'Done')}
          {!!order.canConfirm && button('confirm', 'check', 'Accept', 'good')}
          {!!order.canConfirm && button('reject', 'undo', 'Send back')}
          {!!order.canUnclaim && button('unclaim', 'undo', 'Give up')}
          {!!order.canEdit && (
            <Button
              icon="cog"
              selected={open}
              tooltip="How often to do it, and what it waits for"
              onClick={() => setOpen(!open)}
            />
          )}
          {!!order.canCancel && (
            <Button.Confirm
              icon="trash"
              tooltip="Take it down"
              confirmContent="Sure?"
              onClick={() => act('cancel', { id: order.id })}
            />
          )}
        </>
      }
    >
      {order.kind === 'make' && !done && (
        <Box mt={0.5}>
          <Meter label="Made" value={order.made} goal={order.amount} />
        </Box>
      )}
      {!done &&
        order.conditions.map((condition, index) => (
          <Box key={index} mt={0.3}>
            <Icon
              name={condition.met ? 'check' : 'hourglass-half'}
              color={condition.met ? 'good' : 'average'}
              mr={1}
            />
            {condition.met ? 'Met: ' : 'Waits for '}
            {condition.text}{' '}
            {!!order.canEdit && !!open && (
              <Button
                icon="times"
                tooltip="Remove"
                onClick={() =>
                  act('remove_condition', { id: order.id, index: index + 1 })
                }
              />
            )}
          </Box>
        ))}
      {!!order.canEdit && !!open && <Rules order={order} />}
    </Line>
  );
};

/** Asks the workshops for something from the list of all they can make. */
const Make = () => {
  const { act, data } = useBackend<OrdersData>();
  const { makes = [], max_make = 20 } = data;
  const [search, setSearch] = useState('');
  const [item, setItem] = useState('');
  const [count, setCount] = useState(3);
  const wanted = search.trim().toLowerCase();
  const found = wanted
    ? makes.filter((name) => name.toLowerCase().includes(wanted))
    : [];
  return (
    <Section title="Have something made">
      <Box className="Form">
        <Box className="Form__grow">
          <Input
            fluid
            value={item || search}
            placeholder="Bed, beer, pickaxe..."
            onChange={(value) => {
              setItem('');
              setSearch(value);
            }}
          />
        </Box>
        <NumberInput
          value={count}
          minValue={1}
          maxValue={max_make}
          step={1}
          onChange={setCount}
        />
        <Button
          icon="hammer"
          disabled={!item}
          onClick={() => {
            act('make', { item, amount: count });
            setItem('');
            setSearch('');
          }}
        >
          Order it
        </Button>
      </Box>
      {!item && !!wanted && (
        <Box className="Choices" mt={1}>
          {found.slice(0, 24).map((name) => (
            <Button key={name} onClick={() => setItem(name)}>
              {sentence(name)}
            </Button>
          ))}
          {found.length === 0 && 'No workshop makes that.'}
          {found.length > 24 && (
            <Box color="label">and {found.length - 24} more</Box>
          )}
        </Box>
      )}
    </Section>
  );
};

const Write = () => {
  const { act, data } = useBackend<OrdersData>();
  const [text, setText] = useState('');
  const post = () => {
    if (text.trim()) {
      act('post', { text });
      setText('');
    }
  };
  return (
    <Section title="Write an order of your own">
      <Box className="Form">
        <Box className="Form__grow">
          <Input
            fluid
            value={text}
            maxLength={data.max_length}
            placeholder="Smooth the dining hall"
            onChange={setText}
            onEnter={post}
          />
        </Box>
        <Button icon="thumbtack" disabled={!text.trim()} onClick={post}>
          Post
        </Button>
      </Box>
    </Section>
  );
};

const clothesNeeded = ({ tunics, boots }: Clothes) => {
  const needs = [
    tunics > 0 && `${tunics} ${tunics === 1 ? 'tunic' : 'tunics'}`,
    boots > 0 && `${boots} ${boots === 1 ? 'pair' : 'pairs'} of boots`,
  ].filter(Boolean);
  return needs.length > 0
    ? `Needed: ${needs.join(' and ')}.`
    : 'Nobody needs new clothes.';
};

/** The fortress's own orders for clothes. */
const KeepClothed = () => {
  const { act, data } = useBackend<OrdersData>();
  const { clothes } = data;
  return (
    <Section title="Clothes">
      <Line
        name={clothesNeeded(clothes)}
        text={
          clothes.table
            ? 'Tailors mend old clothes and make as many new ones as are needed.'
            : "Clothes are made and mended at a tailor's table. There is none yet."
        }
        buttons={
          <Button.Checkbox
            checked={!!clothes.keep}
            disabled={!clothes.can_set}
            onClick={() => act('keep_clothed')}
          >
            Keep everybody dressed
          </Button.Checkbox>
        }
      />
    </Section>
  );
};

/** The orders themselves, shared with the job board's own window. */
export const OrdersPage = () => {
  const { data } = useBackend<OrdersData>();
  const { orders = [], can_post, makes = [], clothes } = data;
  return (
    <>
      {!!can_post && makes.length > 0 && <Make />}
      {!!can_post && <Write />}
      {orders.length === 0 && (
        <Section>
          <Nothing>
            {can_post
              ? 'There are no orders.'
              : 'There are no orders. The leader and the manager post them.'}
          </Nothing>
        </Section>
      )}
      {STATES.map((state) => {
        const group = orders.filter((order) => order.state === state.id);
        return (
          group.length > 0 && (
            <Section key={state.id} title={state.title}>
              {group.map((order) => (
                <OrderLine key={order.id} order={order} />
              ))}
            </Section>
          )
        );
      })}
      {!!clothes && <KeepClothed />}
    </>
  );
};
