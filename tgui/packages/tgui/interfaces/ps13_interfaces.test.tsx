/**
 * @jest-environment node
 */
import { renderToStaticMarkup } from 'react-dom/server';

import { _AdventureTalk as AdventureTalk } from './_AdventureTalk';
import { _Anvil as Anvil } from './_Anvil';
import { _BuilderHammer as BuilderHammer } from './_BuilderHammer';
import { _Cookbook as Cookbook } from './_Cookbook';
import { _Damaz as Damaz } from './_Damaz';
import { _DwarfAltar as DwarfAltar } from './_DwarfAltar';
import { _EmoteMenu as EmoteMenu } from './_EmoteMenu';
import { NoblesPage } from './_Fortress/Nobles';
import { OrdersPage } from './_Fortress/Orders';
import { OverviewPage } from './_Fortress/Overview';
import { SquadsPage } from './_Fortress/Squads';
import { FortressesPage } from './_FortressMenu/Fortresses';
import { StartPage } from './_FortressMenu/Start';
import { WorldPage } from './_FortressMenu/World';
import { _JobBoard as JobBoard } from './_JobBoard';
import { _March as March } from './_March';
import { _Notes as Notes } from './_Notes';
import { _Pick as Pick, heightFor } from './_Pick';
import { wholeColour } from './_PlayerMenu/Colours';
import { keyName, KeysPage, pressed } from './_PlayerMenu/Keys';
import { beardName, LooksPage } from './_PlayerMenu/Looks';
import { SettingsPage } from './_PlayerMenu/Settings';
import { TradePage } from './_PlayerMenu/Trade';
import { _Sign as Sign } from './_Sign';
import { _SkillPanel as SkillPanel } from './_SkillPanel';
import { _Stack as StackWindow, howMany } from './_Stack';
import { _TradeDepot as TradeDepot } from './_TradeDepot';
import { _Vote as Vote } from './_Vote';
import { _Workshop as Workshop } from './_Workshop';
import { groupsOf } from './common/dwarf/Catalogue';
import { placeAt, resultOf } from './common/forging/rules';
import { colourOf, hotColour } from './common/forging/scene';
import { outlineOf, shapeNames } from './common/forging/shapes';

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
      KeyListener: () => null,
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

// The map itself is drawn on a canvas, which this test has none of.
jest.mock('./common/WorldCanvas', () => ({
  LayerButtons: () => null,
  Legends: () => null,
  WorldCanvas: () => null,
}));

describe('PS13 TGUI interfaces', () => {
  beforeEach(() => {
    mockAct.mockReset();
    mockData = {};
    mockLocalState = {};
  });

  const need = (id: string, amount: number) => ({
    id,
    name: id,
    amount,
    picture: 'AAAA',
  });

  it('groups a catalogue in the order given and keeps unnamed groups', () => {
    const things = ['b', 'a', 'x', 'b'].map((group, i) => ({
      id: `${i}`,
      name: 'thing',
      group,
      picture: '',
    }));
    expect(groupsOf(things, ['a', 'b', 'c'])).toEqual(['a', 'b', 'x']);
  });

  it('shows what the building hammer builds and what the chosen one takes', () => {
    expect(() => renderToStaticMarkup(<BuilderHammer />)).not.toThrow();
    mockData = {
      blueprints: [
        {
          id: 'wall',
          name: 'wall',
          group: 'construction',
          picture: 'AAAA',
          wide: 1,
          high: 1,
          needs: [need('stone', 4)],
        },
        {
          id: 'depot',
          name: 'trade depot',
          group: 'construction',
          picture: 'AAAA',
          wide: 5,
          high: 5,
          needs: [],
        },
      ],
      chosen: 'wall',
    };
    const html = renderToStaticMarkup(<BuilderHammer />);
    expect(html).toContain('Wall');
    expect(html).toContain('Trade depot');
    expect(html).toContain('Stone');
    expect(html).toContain('Build this');
  });

  it('counts what lies on a workshop table', () => {
    expect(() => renderToStaticMarkup(<Workshop />)).not.toThrow();
    mockData = {
      recipes: [
        {
          id: 'dagger',
          name: 'dagger',
          text: 'Small and sharp.',
          picture: 'AAAA',
          makes: 1,
          needs: [need('blade', 1), need('leather', 2)],
        },
      ],
      chosen: 'dagger',
      have: { blade: 1 },
      begun: true,
      ready: false,
      busy: false,
    };
    let html = renderToStaticMarkup(<Workshop />);
    expect(html).toContain('1 of 1');
    expect(html).toContain('0 of 2');
    expect(html).toContain('Take everything back');
    expect(html).not.toContain('Put it together');
    mockData = { ...mockData, have: { blade: 1, leather: 2 }, ready: true };
    html = renderToStaticMarkup(<Workshop />);
    expect(html).toContain('Put it together');
  });

  it('takes the hammer to and fro and tells what a blow does', () => {
    expect([0, 0.25, 1, 1.5, 2, 2.25].map(placeAt)).toEqual([
      0, 0.25, 1, 0.5, 0, 0.25,
    ]);
    const work = {
      spots: [0.3, 0.7],
      width: 0.1,
      true_part: 0.4,
      glance_part: 1.7,
    };
    expect(resultOf(0.31, work)).toBe('true');
    expect(resultOf(0.66, work)).toBe('good');
    expect(resultOf(0.78, work)).toBe('glance');
    expect(resultOf(0.5, work)).toBe('miss');
  });

  it('turns a bar into every shape without a break in the metal', () => {
    for (const shape of shapeNames) {
      for (const part of [0, 0.3, 0.7, 1]) {
        const outline = outlineOf(shape, part);
        expect(outline.length).toBeGreaterThan(0.6);
        expect(outline.length).toBeLessThanOrEqual(1);
        for (let at = 0.005; at < 1; at += 0.01) {
          const slice = outline.slice(at);
          expect(slice.near).toBeGreaterThan(slice.far);
          expect(slice.holeNear).toBeLessThanOrEqual(slice.near);
          expect(slice.holeFar).toBeGreaterThanOrEqual(slice.far);
          expect(slice.high).toBeGreaterThan(0);
        }
      }
    }
    expect(outlineOf('nothing known', 1)).toBe(outlineOf('bar', 0));
  });

  it('shows cold metal in its own colour and hot metal glowing', () => {
    expect(colourOf('#8060ff')).toEqual([128, 96, 255]);
    expect(colourOf(null)).toEqual(colourOf(''));
    const copper = colourOf('#b87333');
    const [r, g, b] = hotColour(copper, 1);
    expect(r).toBeGreaterThan(g);
    expect(g).toBeGreaterThan(b);
    expect(hotColour(copper, 0)[0]).toBeLessThan(r);
  });

  it('leads the smith from the choice to the finished piece', () => {
    expect(() => renderToStaticMarkup(<Anvil />)).not.toThrow();
    const recipe = (id: string) => ({
      id,
      name: id,
      group: 'weapons',
      picture: 'AAAA',
      makes: '1',
    });
    const common = {
      recipes: [recipe('dagger'), recipe('steel ingot')],
      metal: 'copper',
      heat: 300,
      hottest: 350,
      why_not: null,
    };
    mockData = { ...common, fitting: ['dagger'] };
    let html = renderToStaticMarkup(<Anvil />);
    expect(html).toContain('Dagger');
    expect(html).not.toContain('Steel ingot');
    const forging = {
      ...common,
      thing: 'dagger',
      broken: false,
      shape: 'short blade',
      color: '#b87333',
      shaped: false,
      work: 3,
      needed: 11,
      soundness: 6,
      sound: 6,
      quality: 'poorly-crafted',
      better: 'decently-crafted',
      can_better: true,
      masterwork: 0,
      spots: [0.3, 0.7],
      width: 0.07,
      true_part: 0.4,
      glance_part: 1.7,
      pass_time: 2.5,
      blow: null,
    };
    mockData = forging;
    html = renderToStaticMarkup(<Anvil />);
    expect(html).toContain('Strike (Space)');
    expect(html).toContain('Strike when the hammer is over a thick spot.');
    expect(html).toContain('0 of 6');
    expect(html).not.toContain('masterwork');
    mockData = { ...forging, soundness: 1 };
    expect(renderToStaticMarkup(<Anvil />)).toContain(
      'One more crack breaks the metal.',
    );
    mockData = { ...forging, why_not: 'The ingot is cold.' };
    expect(renderToStaticMarkup(<Anvil />)).toContain('The ingot is cold.');
    mockData = { ...forging, broken: true };
    expect(renderToStaticMarkup(<Anvil />)).toContain('The metal broke.');
    mockData = { ...forging, work: 11, masterwork: 20, can_better: false };
    expect(renderToStaticMarkup(<Anvil />)).toContain(
      'It can’t be made any better.',
    );
    mockData = { ...forging, work: 11 };
    html = renderToStaticMarkup(<Anvil />);
    expect(html).toContain('Go on for finer work');
    expect(html).not.toContain('Strike (Space)');
  });

  it('offers only as many as a stack is enough for', () => {
    expect(howMany(0)).toEqual([]);
    expect(howMany(1)).toEqual([1]);
    expect(howMany(7)).toEqual([1, 5, 7]);
    expect(howMany(10)).toEqual([1, 5, 10]);
    expect(() => renderToStaticMarkup(<StackWindow />)).not.toThrow();
  });

  it('says how many dishes a cook has still to learn', () => {
    expect(() => renderToStaticMarkup(<Cookbook />)).not.toThrow();
    mockData = {
      dishes: [
        {
          id: 'salad',
          name: 'salad',
          group: 'Bowl',
          picture: 'AAAA',
          needs: [need('carrot', 1)],
          skill: 1,
        },
      ],
      unknown: 4,
    };
    const html = renderToStaticMarkup(<Cookbook />);
    expect(html).toContain('Salad');
    expect(html).toContain('4 more dishes');

    mockData = { dishes: [], unknown: 30 };
    const none = renderToStaticMarkup(<Cookbook />);
    expect(none).toContain('You don’t know any dishes yet.');
    expect(none).not.toContain('Nothing by that name.');
  });

  it('gives a few answers a number key and many a search line', () => {
    const line = (name: string) => ({
      name,
      text: null,
      picture: null,
      icon: 'link',
    });
    mockData = {
      question: 'What will you carve?',
      lines: [line('an engraving'), line('an arrow slit')],
    };
    const few = renderToStaticMarkup(<Pick />);
    expect(few).toContain('What will you carve?');
    expect(few).toMatch(/An arrow slit.*Answer__key">2</);

    mockData.lines = Array.from({ length: 10 }, (_, i) => line(`tune ${i}`));
    const many = renderToStaticMarkup(<Pick />);
    expect(many).toContain('Tune 9');
    expect(many).not.toContain('Answer__key');
    expect(heightFor(2)).toBeLessThan(heightFor(5));
    expect(heightFor(200)).toBe(600);
  });

  it('shows the newest note first and what somebody is after', () => {
    mockData = { notes: ['The first', 'The second'], aims: ['Find the axe.'] };
    const html = renderToStaticMarkup(<Notes />);
    expect(html).toMatch(/Find the axe.*The second.*The first/);
    mockData = { notes: [], aims: [] };
    const empty = renderToStaticMarkup(<Notes />);
    expect(empty).toContain('You have not written anything.');
    expect(empty).not.toContain('What you are after');
  });

  it('lets everybody vote for a mayor and only the mayor issue mandates', () => {
    mockData = {
      positions: [],
      mandates: [],
      election: {
        candidates: [
          { key: 'a', name: 'Urist', is_npc: false },
          { key: 'b', name: 'Doren', is_npc: true },
        ],
        mine: 'b',
        time_left: '2 minutes',
      },
    };
    const html = renderToStaticMarkup(<NoblesPage />);
    expect(html).toMatch(/Urist.*player.*Vote.*Doren.*Your vote/);
    expect(html).not.toContain('Issue a mandate');
  });

  it('shows the favor, the rituals and what the altar takes', () => {
    expect(() => renderToStaticMarkup(<DwarfAltar />)).not.toThrow();

    mockData = {
      favor: 100,
      busy: false,
      rituals: [
        {
          name: 'Ritual of earth',
          cost: 150,
          desc: 'Two to four seeds for your farms.',
          path: '/datum/ritual/seeds',
          picture: 'AAAA',
        },
      ],
      offerings: [{ name: 'diamond', favor: 50, picture: 'AAAA' }],
    };
    const html = renderToStaticMarkup(<DwarfAltar />);
    expect(html).toContain('Ritual of earth');
    expect(html).toContain('150 favor');
    expect(html).toContain('Diamond');
  });

  it('puts emotes under what they are done with', () => {
    expect(() => renderToStaticMarkup(<EmoteMenu />)).not.toThrow();

    mockData = {
      emotes: [
        { key: 'laugh', name: 'Laugh', group: 'Voice' },
        { key: 'wave', name: 'Wave', group: 'Body' },
      ],
    };
    const html = renderToStaticMarkup(<EmoteMenu />);
    expect(html.indexOf('Body')).toBeLessThan(html.indexOf('Wave'));
    expect(html.indexOf('Wave')).toBeLessThan(html.indexOf('Voice'));
    expect(html).not.toContain('Face');
  });

  it('starts a sign from what is carved in it', () => {
    expect(() => renderToStaticMarkup(<Sign />)).not.toThrow();

    mockData = {
      decals: [{ id: 'anvil', name: 'anvil', picture: 'QUFB' }],
      most: 1024,
      text: 'Forge Hall',
      left: 'anvil',
      right: 'none',
      colour: '#d2553f',
    };
    const html = renderToStaticMarkup(<Sign />);
    expect(html).toContain('Forge Hall');
    expect(html).toContain('Decal--chosen');
    expect(html).toContain('background-color:#d2553f');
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

  it('shows equal goods at the depot as one line without a stray 0', () => {
    const good = {
      pieces: 1,
      value: 'about 50',
      weight: 1,
      have: 1,
      offered: 0,
      note: null,
      picture: 'cup',
    };
    mockData = {
      caravan: 'the mountain homes',
      can_trade: true,
      pictures: { cup: 'AAAA' },
      ours: [
        { ...good, id: 'a', name: 'cup', have: 3, wanted: 0 },
        { ...good, id: 'b', name: 'lute', wanted: 1 },
      ],
      theirs: [],
      counter: 'a steel sword',
    };
    const html = renderToStaticMarkup(<TradeDepot />);
    expect(html).toContain('Worth about 50 each');
    expect(html).toContain('All 3');
    expect(html).not.toContain('Cup0');
    expect(html).toMatch(/Lute.*wanted/);
    expect(html).toContain('if you added a steel sword.');
  });

  it('shows the running vote, or the votes that can be started', () => {
    mockData = {
      mode: 'custom',
      question: 'shall we dig deeper?',
      choices: [
        { name: 'yes', votes: 3 },
        { name: 'no', votes: 1 },
      ],
      selected_choice: 1,
      time_remaining: 42,
    };
    const running = renderToStaticMarkup(<Vote />);
    expect(running).toContain('Shall we dig deeper?');
    expect(running).toContain('width:75%');
    expect(running).toContain('your vote, 3 votes');

    mockData = { mode: null, choices: [], allow_vote_map: true };
    const idle = renderToStaticMarkup(<Vote />);
    expect(idle).toContain('Which map comes next.');
    expect(idle).not.toContain('Ask something else');
  });

  it('lets only the king write grudges', () => {
    mockData = { entries: [], king: false };
    expect(renderToStaticMarkup(<Damaz />)).not.toContain('Write it down');
  });

  it('sells a stall’s goods by kind and names the price of what you hold', () => {
    const ware = { price: 6, picture: 'AAAA' };
    mockData = {
      name: 'Kadol',
      role: 'trader',
      greeting: 'Have a look.',
      coin: 48,
      rumours: [],
      quests: [],
      goods: [
        { ...ware, id: 'a', name: 'Copper dagger', category: 'Weapons' },
        { ...ware, id: 'b', name: 'Rope', category: 'Supplies' },
      ],
      held: 'iron ingot',
      held_price: 9,
    };
    const html = renderToStaticMarkup(<AdventureTalk />);
    expect(html).toContain('Copper dagger');
    expect(html).not.toContain('Rope');
    expect(html).toContain('Sell for 9');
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

  it('shows where the squads can be sent and who is away', () => {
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
            blows: 100,
            lasts: 100,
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
          watch: 5000,
          first: 20000,
          everybody: 30000,
          hostile: true,
          quiet: false,
          kinds: [{ kind: 'rescue', about: 'Creep in.', refusal: null }],
          captives: ['Urist Taken'],
          goods: ['Oathsong'],
        },
      ],
    };
    const html = renderToStaticMarkup(<SquadsPage />);
    expect(html).toContain('On the way to Dimhole, home in about 12 minutes');
    expect(html).toContain('The watch is weaker than your people');
    expect(html).toContain('an attack are stronger than your people');
    expect(html).toContain('burn it, is far stronger than your people');
    expect(html).toContain('Held there: Urist Taken.');
    expect(html).toContain('Free captives');
    expect(html).toContain('An older raid');
  });

  it('shows the sites the fortress holds and asks who marches along', () => {
    const squad = (id: string, name: string) => ({
      id,
      name,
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
        going: 2,
        volunteers: 1,
        blows: 100,
        lasts: 100,
      },
    });
    mockData = {
      squads: [squad('1', 'Axe Guard'), squad('2', 'The Picks')],
      commander: true,
      commander_name: 'Urist',
      max_squads: 2,
      max_members: 10,
      free: [],
      missions: [
        {
          id: '4',
          squad: 'The Spears',
          site: 'Dimhole',
          kind: 'conquer',
          state: 'gathering',
          names: [],
          minutes: null,
          march: 'asked',
        },
      ],
      mission_sites: [
        {
          name: 'Gorehold',
          about: 'dark fortress the fortress holds',
          race: 'goblin',
          minutes: 5,
          guards: 0,
          watch: 0,
          first: 0,
          everybody: 0,
          ours: true,
          hostile: false,
          quiet: false,
          kinds: [{ kind: 'garrison', about: 'Join.', refusal: null }],
          captives: [],
          goods: [],
        },
      ],
      holdings: [
        {
          name: 'Gorehold',
          about: 'dark fortress, taken from The Vile Hordes',
          people: [
            { key: 'a', name: 'Urist Ruler', wounded: false },
            { key: 'b', name: 'Zon Guard', wounded: true },
          ],
          need: 3,
          sends: 'goods',
          levies: ['goods', 'workers', 'nothing'],
          goods: 8,
          levy_minutes: 90,
          mood: 'restless',
          rises: true,
          change: 1,
          threat: { count: 9, minutes: 20 },
        },
      ],
    };
    const html = renderToStaticMarkup(<SquadsPage />);
    expect(html).toContain('March along');
    expect(html).toContain('Urist Ruler');
    expect(html).toContain('administrator');
    expect(html).toContain('the people are restless');
    expect(html).toContain('8 things from its stores every year');
    expect(html).toContain('About 9 of its old owners march on it');
    expect(html).toContain('Join the garrison');
    expect(html).toContain('The Picks');
    expect(html).toContain('1 player will be asked to march along');
    expect(html).not.toContain('The watch is');
  });

  it('shows a player who marches along what happens and what they can do', () => {
    mockData = {
      site: 'Gorehold',
      purpose: 'to conquer it',
      state: 'there',
      minutes: 5,
      party: [
        { name: 'Urist', you: 1, wounds: 30, down: 0, dead: 0, ran: 0 },
        { name: 'Zon', you: 0, wounds: 100, down: 1, dead: 0, ran: 0 },
      ],
      goods: 0,
      story: ['You set out.', 'The fight goes on.'],
      doing: 'rest',
      ask: {
        text: 'Where do you stand?',
        seconds: 30,
        choices: [{ id: 'front', name: 'Stand in front', about: 'Surer.' }],
      },
      waiting: 0,
    };
    const html = renderToStaticMarkup(<March />);
    expect(html).toContain('Where do you stand?');
    expect(html).toContain('Stand in front');
    expect(html).toContain('on the ground');
    expect(html).toContain('The fight goes on.');
    expect(html).not.toMatch(/[a-z.]0|>0</i);

    mockData = {
      site: 'Gorehold',
      captive: { minutes: 4, wait: 0, chance: 30, wounds: 40 },
    };
    const held = renderToStaticMarkup(<March />);
    expect(held).toContain('Captive in Gorehold');
    expect(held).toContain('Try it now');
    expect(held).toContain('Give this dwarf up');
  });

  it('shows no stray 0 in the lobby where the game sends FALSE as 0', () => {
    const stray = /[a-z.]0|>0</i;
    const row = {
      id: 'a',
      name: 'Rigoth',
      owner: 'erib',
      mine: 0,
      member: 0,
      players: 2,
      state: 'asleep',
      running: 0,
      private: 0,
      fallen: 0,
      place: null,
      action: 'none',
      refusal: null,
    };
    const player = { key: 'b', name: 'erib', leader: 0, you: 0 };
    const roster = {
      manage: 0,
      admin: 0,
      allow_private: 0,
      away_days: 30,
      status: 'parked',
      stopping: 0,
      updating: 0,
      open_to_all: 0,
      leader_only: 0,
      ai_work: 0,
      members: [{ ...player, online: 0, days: 3, visits: 2, works: 0 }],
      invited: [{ key: 'c', name: 'urist', when: null }],
      requests: [],
      banned: [],
    };
    mockData = {
      party: { leads: 0, members: [player], invited: [player], limit: 7 },
      invites: [],
      requests: [],
      lobby: [],
      fortresses: [row, { ...row, id: 'd', fallen: 1 }],
      found_refusal: null,
    };
    const start = renderToStaticMarkup(<StartPage />);
    expect(start).toContain('Rigoth');
    expect(start).toContain('erib led it.');
    expect(start).not.toMatch(stray);

    for (const manage of [0, 1]) {
      mockData = {
        fortress: { ...row, chronicle: [], roster: { ...roster, manage } },
      };
      const detail = renderToStaticMarkup(<FortressesPage />);
      expect(detail).toContain('urist');
      expect(detail).not.toMatch(stray);
    }

    mockData = {
      making: 0,
      map: {},
      fortresses: [],
      found: [],
      wants: [],
      suggestion: 'Rigoth',
      refusal: null,
      allow_private: 0,
      selected: {
        x: 1,
        y: 1,
        description: 'a wood',
        river: 'none',
        refusal: null,
        neighbours: [],
        home: null,
        told: [],
      },
    };
    const world = renderToStaticMarkup(<WorldPage />);
    expect(world).toContain('Pack the wagon');
    expect(world).not.toMatch(stray);
  });
});
