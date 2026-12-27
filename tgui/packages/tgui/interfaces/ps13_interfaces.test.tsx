/**
 * @jest-environment node
 */
import { renderToStaticMarkup } from 'react-dom/server';

import { _BuilderHammer as BuilderHammer } from './_BuilderHammer';
import { _DwarfAltar as DwarfAltar } from './_DwarfAltar';
import { _EmoteMenu as EmoteMenu } from './_EmoteMenu';
import { _FortressOverview as FortressOverview } from './_FortressOverview';
import { _JobBoard as JobBoard } from './_JobBoard';
import { _Sign as Sign } from './_Sign';
import { _SkillPanel as SkillPanel } from './_SkillPanel';
import { _SkillPrefs as SkillPrefs } from './_SkillPrefs';
import { _Squads as Squads } from './_Squads';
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
      Collapsible: divWrap('div'),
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

  it('renders _SkillPrefs safely with empty and populated data', () => {
    expect(() => renderToStaticMarkup(<SkillPrefs />)).not.toThrow();

    mockData = {
      available: 5,
      per_skill: 3,
      skills: [
        {
          path: '/datum/skill/mining',
          name: 'Mining',
          desc: 'Digging rock',
          rank: 'Novice',
          lvl: 2,
        },
      ],
    };
    const html = renderToStaticMarkup(<SkillPrefs />);
    expect(html).toContain('Available skill points: 5');
    expect(html).toContain('Mining');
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

  it('renders _FortressOverview safely with AI position holders', () => {
    mockData = {
      can_manage: true,
      is_leader: true,
      title: 'Hamlet',
      title_rank: 2,
      population: 6,
      peak_population: 6,
      created_wealth: 5500,
      exported_wealth: 0,
      trade_enabled: false,
      artifacts: [],
      next_title: null,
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
      election_active: false,
      mandates: [],
      civilian_alert_active: false,
      active_alert_burrow: null,
      max_burrows: 8,
      max_side: 30,
      current_pos: { x: 10, y: 10, z: 1, storey: 0 },
      dwarves: [
        { key: 'u1', name: 'Urist Helper', squad: false, is_npc: true },
      ],
      burrows: [],
      chronicle: [],
    };
    const html = renderToStaticMarkup(<FortressOverview />);
    expect(html).toContain('Hamlet');
    expect(html).toContain('Nobles &amp; Mandates');
  });

  it('renders _FortressOverview First Steps checklist for a new outpost', () => {
    mockData = {
      can_manage: true,
      title: 'Outpost',
      title_rank: 1,
      population: 5,
      peak_population: 5,
      created_wealth: 0,
      exported_wealth: 0,
      trade_enabled: false,
      artifacts: [],
      next_title: null,
      positions: [],
      election_active: false,
      mandates: [],
      civilian_alert_active: false,
      active_alert_burrow: null,
      max_burrows: 8,
      max_side: 30,
      current_pos: { x: 10, y: 10, z: 1, storey: 0 },
      dwarves: [],
      burrows: [],
      chronicle: [],
      first_steps: {
        done: 2,
        total: 6,
        steps: [
          {
            id: 'shelter',
            title: 'Shelter',
            tip: 'Dig stairs into underground rock.',
            wiki: 'fortress/storeys.html',
            done: true,
          },
          {
            id: 'food',
            title: 'Food',
            tip: 'Plant an underground farm plot.',
            wiki: 'fortress/stockpiles.html',
            done: true,
          },
        ],
      },
    };
    const html = renderToStaticMarkup(<FortressOverview />);
    expect(html).toContain('New Fortress Checklist (2/6)');
    expect(html).toContain('Open Player Wiki');
  });

  it('renders _Squads with orders, a route and enemies in sight', () => {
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
    const html = renderToStaticMarkup(<Squads />);
    expect(html).toContain('kill the troll: 3 tiles west');
    expect(html).toContain('1 spot on the route');
    expect(html).toContain('You see no enemy to kill.');

    mockData = {
      ...mockData,
      squads: [{ ...squad, can_order: false, order: 'none', target: null }],
      targets: [{ name: 'troll, 3 tiles west', ref: '[0x1]' }],
    };
    const outsider = renderToStaticMarkup(<Squads />);
    expect(outsider).not.toContain('Patrol');
    expect(outsider).toContain('None');
  });

  it('renders the missions of _Squads', () => {
    mockData = {
      squads: [
        {
          id: '1',
          name: 'Axe Guard',
          members: [],
          uniform: [],
          order: 'none',
          where: null,
          patrol: 0,
          target: null,
          mine: false,
          can_order: true,
          mission: {
            on_mission: false,
            going: 3,
            watch_odds: { Gorehold: 'weaker than the squad' },
            garrison_odds: { Gorehold: 'stronger than the squad' },
          },
        },
      ],
      commander: true,
      commander_name: 'Urist',
      max_squads: 2,
      max_members: 10,
      free: [],
      missions: [
        {
          squad: 'The Spears',
          site: 'Dimhole',
          kind: 'raid',
          state: 'outbound',
          names: ['Urist Awaybeard'],
          minutes: 12,
        },
      ],
      mission_reports: [{ title: 'An older raid', lines: ['They won.'] }],
      mission_sites: [
        {
          name: 'Gorehold',
          about: 'dark fortress of The Vile Hordes',
          race: 'goblin',
          minutes: 5,
          guards: 13,
          hostile: true,
          quiet: false,
          kinds: [{ kind: 'rescue', about: 'Creep in.', refusal: null }],
          captives: ['Urist Taken'],
          goods: ['Oathsong'],
        },
      ],
    };
    const html = renderToStaticMarkup(<Squads />);
    expect(html).toContain('on the way to Dimhole, home in about 12 minutes');
    expect(html).toContain('The watch is weaker than the squad');
    expect(html).toContain('Held there: Urist Taken.');
    expect(html).toContain('Free captives');
    expect(html).toContain('An older raid');
  });
});
