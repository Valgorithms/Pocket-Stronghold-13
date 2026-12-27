import type { HubBadge } from '../common/dwarf/HubWindow';

/** What every page of the Fortress window gets (dwarfs/code/modules/fortress/fortress_window.dm). */
export type HubData = {
  hub: {
    page: string;
    name: string | null;
    title: string;
    population: number;
    date: string;
    can_manage: boolean;
    standing: string;
    badges: Record<string, HubBadge>;
    note: { text: string; good: boolean } | null;
  };
};

export type DwarfRef = {
  key: string;
  name: string;
};

export type ChronicleEntry = {
  time: string;
  text: string;
};

export type Counted = {
  kind: string;
  count: number;
};
