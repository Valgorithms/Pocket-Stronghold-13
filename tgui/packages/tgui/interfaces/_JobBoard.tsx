import { useState } from 'react';
import { Box, Section, Tabs } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Entries } from './_Fortress/Chronicle';
import { OrdersData, OrdersPage } from './_Fortress/Orders';
import { ChronicleEntry } from './_Fortress/types';
import { amount, plural } from './common/dwarf/parts';

type Data = OrdersData & {
  title: string;
  population: number;
  wealth: number;
  chronicle: ChronicleEntry[];
};

/** The board on the wall: the orders, and what happened to the fortress. */
export const _JobBoard = () => {
  const { data } = useBackend<Data>();
  const { title, population, wealth, chronicle = [] } = data;
  const [tab, setTab] = useState('orders');
  return (
    <Window theme="dwarf" width={600} height={640}>
      <Window.Content scrollable>
        <Box mb={1} color="label">
          {/^[aeiou]/i.test(title) ? 'An' : 'A'} {title} of{' '}
          {plural(population, 'dwarf', 'dwarves')}, worth about {amount(wealth)}
        </Box>
        <Tabs>
          <Tabs.Tab
            selected={tab === 'orders'}
            onClick={() => setTab('orders')}
          >
            Orders
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'chronicle'}
            onClick={() => setTab('chronicle')}
          >
            Chronicle
          </Tabs.Tab>
        </Tabs>
        {tab === 'orders' ? (
          <OrdersPage />
        ) : (
          <Section>
            <Entries entries={chronicle} />
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
