export type HubData = {
  hub: {
    page: string;
    note: { text: string; good: boolean } | null;
    name: string;
    admin: boolean;
    guest: boolean;
    /** What this world is in Fortress Mode: "lobby", "fort" and so on. Null in a round. */
    fortress: string | null;
  };
};
