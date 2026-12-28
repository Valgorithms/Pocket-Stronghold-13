import { ComponentType } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { HubGroup, HubWindow } from '../common/dwarf/HubWindow';
import { plural } from '../common/dwarf/parts';
import { AnimalsPage } from './Animals';
import { BurrowsPage } from './Burrows';
import { ChroniclePage } from './Chronicle';
import { HomePage } from './Home';
import { JusticePage } from './Justice';
import { LabourPage } from './Labour';
import { LearningPage } from './Learning';
import { NoblesPage } from './Nobles';
import { OrdersPage } from './Orders';
import { OverviewPage } from './Overview';
import { PeoplePage } from './People';
import { PetitionsPage } from './Petitions';
import { PlanPage } from './Plan';
import { SquadsPage } from './Squads';
import { StocksPage } from './Stocks';
import { HubData } from './types';

const GROUPS: HubGroup[] = [
  {
    name: 'Fortress',
    pages: [
      { id: 'overview', name: 'Overview', icon: 'landmark' },
      {
        id: 'people',
        name: 'People',
        icon: 'users',
        hint: 'Who lives here, what they are doing and what they are to you.',
      },
      {
        id: 'nobles',
        name: 'Nobles',
        icon: 'crown',
        hint: 'Who holds which position, and what the nobles want made.',
      },
      {
        id: 'petitions',
        name: 'Petitions',
        icon: 'handshake',
        hint: 'What people ask of the fortress, and what it has promised.',
      },
      {
        id: 'learning',
        name: 'Guilds and library',
        icon: 'graduation-cap',
        hint: 'The guilds of the fortress, and what its scholars study.',
      },
      {
        id: 'chronicle',
        name: 'Chronicle',
        icon: 'scroll',
        hint: 'What happened to the fortress, the newest first.',
      },
      {
        id: 'home',
        name: 'Home',
        icon: 'mountain',
        hint: 'The civilization the fortress belongs to.',
      },
    ],
  },
  {
    name: 'Work',
    pages: [
      {
        id: 'orders',
        name: 'Orders',
        icon: 'clipboard-list',
        hint: 'What the fortress needs done. The job board shows the same orders.',
      },
      {
        id: 'plan',
        name: 'Plan',
        icon: 'map',
        hint: 'Mark out work and rooms on the ground around you.',
      },
      {
        id: 'stocks',
        name: 'Stocks',
        icon: 'boxes',
        hint: 'What lies in the stockpiles, and who has which room.',
      },
      {
        id: 'labour',
        name: 'Labour',
        icon: 'hammer',
        hint: 'Which work the dwarves nobody plays may do.',
      },
      {
        id: 'animals',
        name: 'Animals',
        icon: 'paw',
        hint: 'Pastures, and the animals that follow you.',
      },
    ],
  },
  {
    name: 'Defence',
    pages: [
      { id: 'squads', name: 'Squads', icon: 'flag' },
      {
        id: 'burrows',
        name: 'Burrows',
        icon: 'dungeon',
        hint: 'Where the civilians go when you sound the alert.',
      },
      { id: 'justice', name: 'Justice', icon: 'balance-scale' },
    ],
  },
];

const PAGES: Record<string, ComponentType> = {
  overview: OverviewPage,
  people: PeoplePage,
  nobles: NoblesPage,
  petitions: PetitionsPage,
  learning: LearningPage,
  chronicle: ChroniclePage,
  home: HomePage,
  orders: OrdersPage,
  plan: PlanPage,
  stocks: StocksPage,
  labour: LabourPage,
  animals: AnimalsPage,
  squads: SquadsPage,
  burrows: BurrowsPage,
  justice: JusticePage,
};

export const _Fortress = () => {
  const { act, data } = useBackend<HubData>();
  const { hub } = data;
  const Page = PAGES[hub.page] || OverviewPage;
  return (
    <HubWindow
      title="Fortress"
      groups={GROUPS}
      page={hub.page}
      onPage={(page) => act('hub_page', { page })}
      badges={hub.badges}
      place={hub.name || hub.title}
      placeText={
        <>
          {hub.name ? `${hub.title}, ` : ''}
          {plural(hub.population, 'dwarf', 'dwarves')}
          <br />
          {hub.date}
        </>
      }
      foot={hub.standing}
      headButtons={
        <Button icon="book-open" onClick={() => act('open_wiki', { page: '' })}>
          Player wiki
        </Button>
      }
    >
      {!!hub.note && (
        <NoticeBox {...(hub.note.good ? { success: true } : { danger: true })}>
          {hub.note.text}
        </NoticeBox>
      )}
      <Page />
    </HubWindow>
  );
};
