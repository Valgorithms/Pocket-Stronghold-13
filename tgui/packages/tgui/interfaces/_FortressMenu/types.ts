import type { HubBadge } from '../common/dwarf/HubWindow';

/** What every page of the Fortress Menu gets (dwarfs/code/modules/lobby/fortress_menu.dm). */
export type HubData = {
  hub: {
    page: string;
    world: string | null;
    running: number;
    most: number;
    /** The fortress whose wagon is being packed. */
    packing: string | null;
    host: boolean;
    waiting: { id: string; name: string; state: string }[];
    badges: Record<string, HubBadge>;
    note: { text: string; good: boolean } | null;
  };
};

/** An account and how it is named to players. */
export type Account = {
  key: string;
  name: string;
};

/** What a player can do with a fortress (list_row() in fortress_menu.dm). */
export type FortressAction =
  | 'go'
  | 'waiting'
  | 'ask'
  | 'asked'
  | 'reclaim'
  | 'travel'
  | 'road'
  | 'none';

/** One fortress or adventure in a list. */
export type FortressRow = {
  id: string;
  name: string;
  owner: string;
  mine: boolean;
  member: boolean;
  players: number;
  state: string;
  running: boolean;
  private: boolean;
  fallen: boolean;
  /** Where an adventure's party is. Null for a fortress. */
  place: string | null;
  action: FortressAction;
  refusal: string | null;
};
