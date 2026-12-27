import { ComponentType } from 'react';
import { NoticeBox } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { HubGroup, HubWindow } from '../common/dwarf/HubWindow';
import { KeysPage } from './Keys';
import { LooksPage } from './Looks';
import { SettingsPage } from './Settings';
import { TradePage } from './Trade';
import { HubData } from './types';

const PAGES: Record<string, ComponentType> = {
  looks: LooksPage,
  trade: TradePage,
  keys: KeysPage,
};

const menu = (hub: HubData['hub']) => {
  const groups: HubGroup[] = [
    {
      name: 'Your dwarf',
      pages: [
        { id: 'looks', name: 'Looks', icon: 'user' },
        {
          id: 'trade',
          name: 'Trade and skills',
          icon: 'hammer',
          hint: 'What your dwarf brings along and is good at.',
        },
      ],
    },
    {
      name: 'Settings',
      pages: [
        { id: 'screen', name: 'Screen', icon: 'desktop' },
        { id: 'talk', name: 'Talk', icon: 'comment' },
        { id: 'sound', name: 'Sound', icon: 'volume-up' },
        {
          id: 'keys',
          name: 'Keys',
          icon: 'keyboard',
          hint: 'Click a key to change it.',
        },
        { id: 'ghost', name: 'After death', icon: 'ghost' },
      ],
    },
  ];
  if (hub.admin) {
    groups[1].pages.push({ id: 'admin', name: 'Admin', icon: 'shield-alt' });
  }
  return groups;
};

export const _PlayerMenu = () => {
  const { act, data } = useBackend<HubData>();
  const { hub } = data;
  const Page = PAGES[hub.page] || SettingsPage;
  const own = hub.page === 'looks' || hub.page === 'trade';
  return (
    <HubWindow
      title="Character and Settings"
      width={1000}
      height={720}
      groups={menu(hub)}
      page={hub.page}
      onPage={(page) => act('hub_page', { page })}
      place={hub.name}
      foot={
        hub.guest
          ? 'You play as a guest, so nothing is kept after this visit.'
          : 'Every change counts at once and is saved.'
      }
    >
      {!!hub.note && (
        <NoticeBox {...(hub.note.good ? { success: true } : { danger: true })}>
          {hub.note.text}
        </NoticeBox>
      )}
      {!!hub.fortress && !!own && (
        <NoticeBox info>
          {hub.page === 'trade'
            ? 'In Fortress Mode you wake as a dwarf of the fortress, one with this trade if there is one. Your skills count in rounds of Pocket Stronghold.'
            : 'In Fortress Mode you wake as one of the fortress’s own dwarves. These looks are for rounds of Pocket Stronghold.'}
        </NoticeBox>
      )}
      <Page />
    </HubWindow>
  );
};
