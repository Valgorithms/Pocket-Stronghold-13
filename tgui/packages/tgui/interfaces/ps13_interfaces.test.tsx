/**
 * @jest-environment node
 */
import { renderToStaticMarkup } from 'react-dom/server';

import { _BuilderHammer as BuilderHammer } from './_BuilderHammer';
import { _DwarfAltar as DwarfAltar } from './_DwarfAltar';
import { _EmoteMenu as EmoteMenu } from './_EmoteMenu';
import { NoblesPage } from './_Fortress/Nobles';
import { OrdersPage } from './_Fortress/Orders';
import { OverviewPage } from './_Fortress/Overview';
import { SquadsPage } from './_Fortress/Squads';
import { _JobBoard as JobBoard } from './_JobBoard';
import { wholeColour } from './_PlayerMenu/Colours';
import { keyName, KeysPage, pressed } from './_PlayerMenu/Keys';
import { beardName, LooksPage } from './_PlayerMenu/Looks';
import { SettingsPage } from './_PlayerMenu/Settings';
import { TradePage } from './_PlayerMenu/Trade';
import { _Sign as Sign } from './_Sign';
import { _SkillPanel as SkillPanel } from './_SkillPanel';
import { _TradeDepot as TradeDepot } from './_TradeDepot';

const mockAct = jest.fn();
let mockData: Record<string, any> = {};
let mockLocalState: Record<string, any> = {};

jest.mock('../backend', () => ({
  useBackend: () => ({
    act: mockAct,
    data: mockData,
  }),
  useLocalState: (key: string, initial: any) => [
    key in mockLocalState ? mockLocalState[key] : initial,
    (next: any) => {
      mockLocalState[key] = next;
    },
  ],
}));

jest.mock(
  'tgui-core/string',
  () => ({
    capitalize: (str: string) =>
      str ? str.charAt(0).toUpperCase() + str.slice(1) : '',
  }),
  { virtual: true },
);

jest.mock(
  'tgui-core/components',
  () => {
    const React = require('react');
    const divWrap = (tag: string) => (props: any) =>
      React.createElement(
        tag,
        null,
        props.title,
        props.label,
        props.content,
        props.value,
        props.buttons,
        props.children,
      );
    const Button: any = divWrap('button');
    Button.Checkbox = divWrap('button');
    Button.Confirm = divWrap('button');
    const Stack: any = divWrap('div');
    Stack.Item = divWrap('div');
    const Tabs: any = divWrap('div');
    Tabs.Tab = divWrap('button');
    const LabeledList: any = divWrap('div');
    LabeledList.Item = divWrap('div');
    return {
      BlockQuote: divWrap('blockquote'),
      Box: divWrap('div'),
      Button,
      Dropdown: divWrap('div'),
      Icon: divWrap('span'),
      Input: divWrap('div'),
      LabeledList,
      NoticeBox: divWrap('div'),
      NumberInput: divWrap('div'),
      ProgressBar: divWrap('div'),
      Section: divWrap('section'),
      Stack,
      Tabs,
      TextArea: (props: any) =>
        React.createElement('textarea', {
          defaultValue: props.value,
          placeholder: props.placeholder,
        }),
    };
  },
  { virtual: true },
);

jest.mock('../layouts', () => {
  const Window: any = ({ children }: any) => children;
  Window.Content = ({ children }: any) => children;
  return { Window };
});

describe('PS13 TGUI interfaces', () => {
  beforeEach(() => {
    mockAct.mockReset();
    mockData = {};
    mockLocalState = {};
  });

  it('renders _BuilderHammer safely with empty and populated data', () => {
    expect(() => renderToStaticMarkup(<BuilderHammer />)).not.toThrow();

    mockData = {
      blueprints: [
        {
          name: 'construction',
          blueprints: [
            {
              name: 'wall',
              desc: 'a wall',
              icon: 'wall.png',
              path: '/obj/structure/blueprint/wall',
              reqs: [{ name: 'stone', amount: 4, icon: 'stone.png' }],
            },
          ],
        },
      ],
    };
    mockLocalState = { tabIndex: 0, bpIndex: 0 };
    const html = renderToStaticMarkup(<BuilderHammer />);
    expect(html).toContain('Construction');
    expect(html).toContain('Wall');
    expect(html).toContain('x4');
  });

  it('renders _DwarfAltar safely with empty and populated data', () => {
    expect(() => renderToStaticMarkup(<DwarfAltar />)).not.toThrow();

    mockData = {
      favor: 100,
      rituals: [
        {
          name: 'Summon Seeds',
          cost: 50,
          desc: 'Calls forth seeds.',
          path: '/datum/ritual/summon_seeds',
        },
      ],
    };
    const html = renderToStaticMarkup(<DwarfAltar />);
    expect(html).toContain('Armok favor 100');
    expect(html).toContain('Summon Seeds');
  });

  it('renders _EmoteMenu safely with empty and populated data', () => {
    expect(() => renderToStaticMarkup(<EmoteMenu />)).not.toThrow();

    mockData = {
      emotes: [{ key: 'wave', name: 'Wave' }],
    };
    const html = renderToStaticMarkup(<EmoteMenu />);
    expect(html).toContain('Wave');
  });

  it('renders _Sign initialized from server text and preserves local edits', () => {
    mockData = {
      decals: ['anvil', 'none'],
      selected_decal_1: 'anvil',
      selected_decal_2: 'none',
      text: 'Forge Hall',
    };
    const initialHtml = renderToStaticMarkup(<Sign />);
    expect(initialHtml).toContain('Forge Hall');

    mockLocalState = { new_text: 'Updated Forge Hall' };
    const editedHtml = renderToStaticMarkup(<Sign />);
    expect(editedHtml).toContain('Updated Forge Hall');
  });

  it('renders _SkillPanel with top-level playername', () => {
    mockData = {
      playername: 'Urist McMiner',
      skills: [
        {
          path: '/datum/skill/mining',
          name: 'Mining',
          desc: 'Digging rock',
          lvlnum: 2,
          lvl: 'NOVICE',
          exp: 25,
          exp_prog: 25,
          exp_req: 100,
          exp_percent: 0.1,
          max_exp: 1000,
        },
      ],
    };
    const html = renderToStaticMarkup(<SkillPanel />);
    expect(html).toContain('Urist McMiner');
    expect(html).toContain('Mining');
  });

  it('shows the looks of a dwarf without a beard', () => {
    mockData = {
      tones: [
        { id: 'pale', colour: '#fff4e6' },
        { id: 'brown', colour: '#754523' },
      ],
      tunics: [{ id: 'Green', colour: '#469537' }],
      peoples: [{ id: 'dwarf', name: 'Dwarf' }],
      hair_styles: [{ name: 'Braid (High)', picture: 'hair_braid' }],
      beard_styles: [],
      hair_patterns: ['None'],
      slots: ['Urist Copperbeard', ''],
      slot: 1,
      real_name: 'Urist Copperbeard',
      gender: 'female',
      body: null,
      age: 30,
      tone: 'pale',
      eyes: null,
      tunic: 'Green',
      hair: { style: 'Braid (High)', colour: '#b42', pattern: 'None' },
      beard: null,
    };
    const html = renderToStaticMarkup(<LooksPage />);
    expect(html).toContain('Braid (High)');
    expect(html).toContain('New dwarf');
    expect(html).not.toContain('Eyes');
    expect(html).not.toContain('>Beard<');
  });

  it('shows trades and skills, and says when fighting comes', () => {
    mockData = {
      trades: [{ name: 'Miner', kit: 'Pickaxe and shovel' }],
      fighters: [{ name: 'Axedwarf', kit: 'Battleaxe and leather vest' }],
      skills: [{ id: 'mining', name: 'Mining', text: 'Digging rock' }],
      levels: ['Unskilled', 'Novice'],
      trade: 'Miner',
      may_fight: false,
      known: { mining: 1 },
      points: 1,
      highest: 3,
    };
    const html = renderToStaticMarkup(<TradePage />);
    expect(html).toContain('Pick Pick--chosen');
    expect(html).toContain('Novice');
    expect(html).toContain('1 point left');
    expect(html).toContain('after 10 hours of play');
  });

  it('shows each kind of setting, and why one is fixed', () => {
    mockData = {
      groups: [
        {
          name: 'Music',
          settings: [
            { id: 'a', name: 'Lobby', kind: 'switch', value: true },
            {
              id: 'b',
              name: 'Voices',
              kind: 'number',
              value: 40,
              lowest: 0,
              highest: 100,
              unit: '%',
              fixed: 'Not today.',
            },
            { id: 'c', name: 'Shape', kind: 'colour', value: '#ffffff' },
          ],
        },
      ],
    };
    const html = renderToStaticMarkup(<SettingsPage />);
    expect(html).toContain('Switch--on');
    expect(html).toContain('Not today.');
  });

  it('names the keys of an action', () => {
    mockData = {
      actions: [
        { id: 'North', name: 'Walk north', text: '', category: 'MOVEMENT' },
        { id: 'aim', name: 'Aim at the head', text: '', category: 'AIM' },
      ],
      most_keys: 3,
      keys: { North: ['W', 'North'] },
      letters_act: true,
    };
    const html = renderToStaticMarkup(<KeysPage />);
    expect(html).toContain('Walk north');
    expect(html).toContain('Up');
    expect(html).toContain('Aiming');
    expect(html).not.toContain('Aim at the head');
    expect(keyName('CtrlShiftNorth')).toBe('Ctrl + Shift + Up');
    expect(keyName('Numpad8')).toBe('Pad 8');
    expect(keyName('Alt')).toBe('Alt');
  });

  it('tells the game which key was pressed, not the sign on it', () => {
    const event = {
      code: 'Digit1',
      key: '!',
      shiftKey: true,
      altKey: false,
      ctrlKey: false,
      location: 0,
    } as KeyboardEvent;
    expect(pressed(event)).toEqual({
      key: '1',
      alt: false,
      ctrl: false,
      shift: true,
      numpad: false,
    });
  });

  it('writes colours in full and beards by their own name', () => {
    expect(wholeColour('#B42')).toBe('#bb4422');
    expect(beardName('Beard (Dwarf)')).toBe('Dwarf');
    expect(beardName('Moustache (Walrus)')).toBe('Walrus moustache');
    expect(beardName('Shaved')).toBe('Shaved');
  });

  it('renders _TradeDepot goods nobody wants without a stray 0', () => {
    const good = { value: '5', weight: 1, offered: false, note: null };
    mockData = {
      caravan: 'the mountain homes',
      ours: [
        { ...good, ref: 'a', name: 'cup', wanted: 0 },
        { ...good, ref: 'b', name: 'lute', wanted: 1 },
      ],
      theirs: [],
    };
    const html = renderToStaticMarkup(<TradeDepot />);
    expect(html).not.toContain('cup0');
    expect(html).toContain('lute<div>(wanted)</div>');
  });

  it('names the fortress on _JobBoard with the right article', () => {
    mockData = { orders: [], chronicle: [], population: 5, wealth: 0 };
    mockData.title = 'outpost';
    expect(renderToStaticMarkup(<JobBoard />)).toContain(
      'An outpost of 5 dwarves',
    );
    mockData.title = 'hamlet';
    expect(renderToStaticMarkup(<JobBoard />)).toContain(
      'A hamlet of 5 dwarves',
    );
  });

  it('shows the fortress and who holds its positions', () => {
    mockData = {
      hub: { can_manage: true },
      is_leader: true,
      population: 6,
      peak_population: 9,
      created_wealth: 5500,
      exported_wealth: 0,
      trade_enabled: false,
      artifacts: [],
      next_title: {
        name: 'Village',
        population: 10,
        created_wealth: 10000,
        exported_wealth: 0,
      },
      positions: [
        {
          key: 'broker',
          id: 'Broker',
          holder: 'Urist Helper',
          holder_is_npc: true,
          title_needed: 'Outpost',
          unlocked: true,
          appointable: true,
          can_take_over: true,
        },
      ],
      mandates: [],
      dwarves: [{ key: 'u1', name: 'Urist Helper', is_npc: true }],
      chronicle: [],
    };
    const overview = renderToStaticMarkup(<OverviewPage />);
    expect(overview).toContain('To become a village');
    expect(overview).toContain('dwarves, once 9');
    expect(overview).not.toContain('First steps');
    const nobles = renderToStaticMarkup(<NoblesPage />);
    expect(nobles).toContain('Urist Helper');
    expect(nobles).toContain('Take over');
    expect(nobles).toContain('The nobles want nothing made.');
  });

  it('shows the first steps of a new outpost, with the page for each', () => {
    mockData = {
      hub: { can_manage: true },
      population: 5,
      peak_population: 5,
      created_wealth: 0,
      exported_wealth: 0,
      artifacts: [],
      next_title: null,
      chronicle: [],
      first_steps: {
        done: 1,
        total: 2,
        steps: [
          {
            id: 'food',
            title: 'Food',
            tip: 'Plant an underground farm plot.',
            wiki: 'fortress/stockpiles.html',
            done: true,
          },
          {
            id: 'shelter',
            title: 'Shelter',
            tip: 'Dig stairs into underground rock.',
            wiki: 'fortress/storeys.html',
            done: false,
          },
        ],
      },
    };
    const html = renderToStaticMarkup(<OverviewPage />);
    expect(html).toContain('First steps: 1 of 2 done');
    expect(html).toContain('Dig stairs into underground rock.');
    expect(html).toContain('Mark out digging');
    expect(html).not.toContain('Plant an underground farm plot.');
  });

  it('shows orders with what they wait for, and who may post them', () => {
    const order = {
      id: '1',
      text: 'Make beds',
      state: 'open',
      poster: 'Urist',
      claimant: null,
      kind: 'make',
      amount: 5,
      made: 2,
      frequency: 'monthly',
      conditions: [{ text: 'at least 10 wood', met: false }],
      conditionsMet: false,
      canEdit: true,
    };
    mockData = { orders: [order], can_post: true, makes: ['bed'] };
    const manager = renderToStaticMarkup(<OrdersPage />);
    expect(manager).toContain('Have something made');
    expect(manager).toContain('every month');
    expect(manager).toContain('at least 10 wood');
    mockData = { orders: [], can_post: false };
    const dwarf = renderToStaticMarkup(<OrdersPage />);
    expect(dwarf).not.toContain('Have something made');
    expect(dwarf).toContain('The leader and the manager post them.');
  });

  it('shows squads with orders, a route and enemies in sight', () => {
    const squad = {
      id: '1',
      name: 'Axe Guard',
      members: [],
      uniform: [],
      order: 'kill',
      where: '3 tiles west',
      patrol: 1,
      target: 'the troll',
      mine: false,
      can_order: true,
    };
    mockData = {
      squads: [squad],
      commander: true,
      commander_name: 'Urist',
      max_squads: 1,
      max_members: 10,
      free: [],
    };
    const html = renderToStaticMarkup(<SquadsPage />);
    expect(html).toContain('Kill the troll, 3 tiles west.');
    expect(html).toContain('1 spot');
    expect(html).toContain('You see no enemy to kill.');

    mockData = {
      ...mockData,
      squads: [{ ...squad, can_order: false, order: 'none', target: null }],
      targets: [{ name: 'troll, 3 tiles west', ref: '[0x1]' }],
    };
    const outsider = renderToStaticMarkup(<SquadsPage />);
    expect(outsider).not.toContain('Patrol');
    expect(outsider).toContain('No orders.');
  });
});
