import { Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Meter, Nothing, sentence } from '../common/dwarf/parts';

type Guild = {
  craft: string;
  name: string;
  who: string;
  founded: string;
  members: string[];
  mine: boolean;
  hall: string;
};

type Answer = {
  text: string;
  by: string;
  date: string;
  book: string;
  written: boolean;
};

type Data = {
  guilds: Guild[];
  libraries: { name: string; words: string }[];
  /** What is studied now, or null when every question is answered. */
  question: string | null;
  /** How far that is, out of `needed`. */
  progress: number;
  needed: number;
  answers: Answer[];
  scholar: string | null;
};

export const LearningPage = () => {
  const { data } = useBackend<Data>();
  const {
    guilds = [],
    libraries = [],
    question,
    progress,
    needed,
    answers = [],
    scholar,
  } = data;
  return (
    <>
      <Section title="Guilds">
        {guilds.length === 0 && (
          <Nothing>
            No guild yet. Dwarves of the same craft found one once the fortress
            has enough of them.
          </Nothing>
        )}
        {guilds.map((guild) => (
          <Line
            key={guild.craft}
            icon="users"
            name={
              <>
                {guild.name}
                <Chip tone="quiet">{guild.who}</Chip>
                {!!guild.mine && <Chip>yours</Chip>}
              </>
            }
            text={`${guild.hall} Members: ${guild.members.join(', ')}. Founded ${guild.founded}.`}
          />
        ))}
      </Section>
      <Section title="Library">
        {libraries.length === 0 && (
          <Nothing>
            No library yet. Mark one out on the Plan page around a bookcase.
          </Nothing>
        )}
        {libraries.map((library) => (
          <Line
            key={library.name}
            icon="book"
            name={library.name}
            text={`${sentence(library.words)}.`}
          />
        ))}
        <Line
          icon="user-tie"
          name="Scholar"
          text={scholar || 'Nobody. The leader appoints one on the Nobles page.'}
        />
      </Section>
      <Section title="Studies">
        {question ? (
          <Meter label={question} value={progress} goal={needed} />
        ) : (
          <Nothing>Every question is answered.</Nothing>
        )}
        {answers.map((answer) => (
          <Line
            key={answer.book}
            icon="lightbulb"
            name={answer.text}
            text={`Found out by ${answer.by}, ${answer.date}. ${answer.written ? `Written down in "${answer.book}".` : 'Not written down yet.'}`}
          />
        ))}
      </Section>
    </>
  );
};
