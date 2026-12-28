import { ComponentType } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { HubGroup, HubWindow } from '../common/dwarf/HubWindow';
import { AdventurePage } from './Adventure';
import { EmbarkPage } from './Embark';
import { FortressesPage } from './Fortresses';
import { HostingPage } from './Hosting';
import { StartPage } from './Start';
import { HubData } from './types';
import { WorldPage } from './World';

const PAGES: Record<string, ComponentType> = {
  start: StartPage,
  fortresses: FortressesPage,
  world: WorldPage,
  embark: EmbarkPage,
  adventure: AdventurePage,
  hosting: HostingPage,
};

const menu = (hub: HubData['hub']) => {
  const groups: HubGroup[] = [
    {
      name: 'Lobby',
      pages: [
        { id: 'start', name: 'Start', icon: 'fire' },
        {
          id: 'fortresses',
          name: 'Fortresses',
          icon: 'mountain',
          hint: 'Every fortress and adventure of this world.',
        },
        {
          id: 'world',
          name: 'World',
          icon: 'globe',
          hint: 'Pick a site for a fortress of your own, or read what happened here.',
        },
        {
          id: 'adventure',
          name: 'Adventure',
          icon: 'hiking',
          hint: 'Make an adventurer and walk the world.',
        },
      ],
    },
  ];
  if (hub.packing) {
    groups.push({
      name: 'Your wagon',
      pages: [
        {
          id: 'embark',
          name: 'Embark',
          icon: 'box-open',
          hint: 'Who sets out and what the wagon carries.',
        },
      ],
    });
  }
  if (hub.host) {
    groups.push({
      name: 'Host',
      pages: [
        {
          id: 'hosting',
          name: 'Hosting',
          icon: 'server',
          hint: 'What this server allows and how much it runs.',
        },
      ],
    });
  }
  return groups;
};

export const _FortressMenu = () => {
  const { act, data } = useBackend<HubData>();
  const { hub } = data;
  const Page = PAGES[hub.page] || StartPage;
  return (
    <HubWindow
      title="Fortress Menu"
      width={1000}
      height={720}
      groups={menu(hub)}
      page={hub.page}
      onPage={(page) => act('hub_page', { page })}
      badges={hub.badges}
      place={hub.world || 'A new world'}
      placeText={
        hub.world
          ? `${hub.running} of ${hub.most} fortress slots running`
          : 'It is still being made'
      }
      headButtons={
        <Button icon="book-open" onClick={() => act('open_wiki', { page: '' })}>
          Player wiki
        </Button>
      }
    >
      {hub.waiting.map(({ id, name, state }) => (
        <NoticeBox key={id} info>
          <Button
            style={{ float: 'right' }}
            icon="times"
            onClick={() => act('stop_waiting', { id })}
          >
            Stop waiting
          </Button>
          {name} is {state}. You&apos;ll be sent there when it starts.
        </NoticeBox>
      ))}
      {!!hub.note && (
        <NoticeBox {...(hub.note.good ? { success: true } : { danger: true })}>
          {hub.note.text}
        </NoticeBox>
      )}
      <Page />
    </HubWindow>
  );
};
