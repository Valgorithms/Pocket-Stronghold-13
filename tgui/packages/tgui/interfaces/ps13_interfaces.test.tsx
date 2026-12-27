/**
 * @jest-environment node
 */
import { renderToStaticMarkup } from 'react-dom/server';

import { _BuilderHammer as BuilderHammer } from './_BuilderHammer';
import { _DwarfAltar as DwarfAltar } from './_DwarfAltar';
import { _EmoteMenu as EmoteMenu } from './_EmoteMenu';
import { _Sign as Sign } from './_Sign';
import { _SkillPanel as SkillPanel } from './_SkillPanel';
import { _SkillPrefs as SkillPrefs } from './_SkillPrefs';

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
    const Stack: any = divWrap('div');
    Stack.Item = divWrap('div');
    const Tabs: any = divWrap('div');
    Tabs.Tab = divWrap('button');
    const LabeledList: any = divWrap('div');
    LabeledList.Item = divWrap('div');
    return {
      BlockQuote: divWrap('blockquote'),
      Box: divWrap('div'),
      Button: divWrap('button'),
      Icon: divWrap('span'),
      LabeledList,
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
});
