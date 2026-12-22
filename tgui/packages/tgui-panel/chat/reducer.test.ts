import { loadChat } from './actions';
import { chatReducer, initialState } from './reducer';

// Jest can't load tgui-core, which is only published as ES modules.
jest.mock(
  'tgui-core/uuid',
  () => {
    let next = 0;
    return { createUuid: () => `page-${next++}` };
  },
  { virtual: true },
);

const names = (state: any) =>
  state.pages.map((id: string) => state.pageById[id].name);

const saved = (extra: object = {}) => {
  const page = initialState.pageById[initialState.pages[0]];
  return {
    version: initialState.version,
    currentPageId: page.id,
    pages: [page.id],
    pageById: { [page.id]: { ...page } },
    ...extra,
  };
};

describe('Story tab', () => {
  it('is there for a new player', () => {
    expect(names(initialState)).toEqual(['Main', 'Story']);
  });

  it('is added once to settings saved before it existed', () => {
    const state = chatReducer(initialState, loadChat(saved()));
    expect(names(state)).toEqual(['Main', 'Story']);
    expect(state.hasStoryPage).toBe(true);
  });

  it('stays away once the player removed it', () => {
    const state = chatReducer(
      initialState,
      loadChat(saved({ hasStoryPage: true })),
    );
    expect(names(state)).toEqual(['Main']);
  });
});
