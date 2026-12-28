import { Window } from '../layouts';
import { Fishing } from './common/fishing/Fishing';

/** Fishing: the pond seen from the side. */
export const _Angling = () => (
  <Window theme="dwarf" title="Fishing" width={660} height={505}>
    <Window.Content>
      <Fishing />
    </Window.Content>
  </Window>
);
