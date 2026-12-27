import { Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Line, Nothing } from '../common/dwarf/parts';
import { ChronicleEntry } from './types';

/** Lines of the chronicle, the newest first. */
export const Entries = (props: { entries: ChronicleEntry[] }) => {
  const { entries } = props;
  if (!entries.length) {
    return <Nothing>Nothing has been written down yet.</Nothing>;
  }
  return (
    <>
      {[...entries].reverse().map((entry, index) => (
        <Line key={index} name={entry.text} text={entry.time} />
      ))}
    </>
  );
};

export const ChroniclePage = () => {
  const { data } = useBackend<{ chronicle: ChronicleEntry[] }>();
  return (
    <Section>
      <Entries entries={data.chronicle || []} />
    </Section>
  );
};
