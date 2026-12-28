import { useState } from 'react';
import { Button, Input, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Nothing, sentence } from '../common/dwarf/parts';

type Person = {
  key: string;
  name: string;
  you: boolean;
  played: boolean;
  profession: string;
  jobs: string[];
  squad: string | null;
  doing: string | null;
  health: string;
  mood: string;
  tired: string;
  where: string | null;
  bond: string | null;
  family: string[];
  can_talk: boolean;
  can_propose: boolean;
};

type Data = {
  people: Person[];
  others: { name: string; bond: string }[];
  married: boolean;
  hopes: boolean;
};

const BOND_ICON: Record<string, string> = {
  spouse: 'ring',
  mother: 'home',
  father: 'home',
  son: 'child',
  daughter: 'child',
  brother: 'home',
  sister: 'home',
  'kindred spirit': 'heart',
  'close friend': 'smile-beam',
  friend: 'smile',
  acquaintance: 'meh',
  grudge: 'angry',
};

const bondText = (bond: string) =>
  bond === 'grudge' ? 'You hold a grudge' : `Your ${bond}`;

const PersonLine = (props: { person: Person }) => {
  const { act } = useBackend<Data>();
  const { person } = props;
  const about = [
    person.profession +
      (person.played ? '' : `, ${person.doing || 'minding their own affairs'}`),
    person.where === 'here' ? 'beside you' : person.where,
    person.squad && `serves in ${person.squad}`,
    ...person.family,
  ].filter(Boolean);
  return (
    <Line
      icon={person.bond ? BOND_ICON[person.bond] : 'user'}
      name={
        <>
          {person.name}
          {!!person.you && <Chip>you</Chip>}
          {!person.you && !!person.played && <Chip tone="quiet">player</Chip>}
          {person.jobs.map((job) => (
            <Chip key={job}>{job}</Chip>
          ))}
          {person.health !== 'well' && (
            <Chip tone={person.health === 'scratched' ? undefined : 'bad'}>
              {person.health}
            </Chip>
          )}
          {person.mood !== 'calm' && (
            <Chip
              tone={person.mood === 'a little strained' ? undefined : 'bad'}
            >
              {person.mood}
            </Chip>
          )}
          {person.tired !== 'rested' && <Chip>{person.tired}</Chip>}
        </>
      }
      text={`${about.map((words) => sentence(words || '')).join('. ')}.${person.bond ? ` ${bondText(person.bond)}.` : ''}`}
      buttons={
        <>
          {!!person.can_talk && (
            <Button
              icon="comments"
              onClick={() => act('talk', { key: person.key })}
            >
              Talk
            </Button>
          )}
          {!!person.can_propose && (
            <Button.Confirm
              icon="ring"
              onClick={() => act('propose', { key: person.key })}
            >
              Propose
            </Button.Confirm>
          )}
        </>
      }
    />
  );
};

export const PeoplePage = () => {
  const { act, data } = useBackend<Data>();
  const { people = [], others = [], married, hopes } = data;
  const [search, setSearch] = useState('');
  const wanted = search.trim().toLowerCase();
  const shown = people
    .filter(
      (person) =>
        !wanted ||
        [
          person.name,
          person.profession,
          person.doing,
          person.squad,
          ...person.jobs,
        ].some((words) => words?.toLowerCase().includes(wanted)),
    )
    .sort(
      (a, b) =>
        Number(!!b.you) - Number(!!a.you) ||
        Number(!!b.can_talk) - Number(!!a.can_talk) ||
        a.name.localeCompare(b.name),
    );
  return (
    <>
      {!!married && (
        <Section title="Your family">
          <Button.Checkbox checked={!!hopes} onClick={() => act('hope')}>
            Hope for a child
          </Button.Checkbox>
        </Section>
      )}
      <Section
        title="Dwarves of the fortress"
        buttons={
          people.length > 6 && (
            <Input
              width="16rem"
              value={search}
              placeholder="Name, trade or squad"
              onChange={setSearch}
            />
          )
        }
      >
        {shown.length === 0 && <Nothing>Nobody like that lives here.</Nothing>}
        {shown.map((person) => (
          <PersonLine key={person.key} person={person} />
        ))}
      </Section>
      {others.length > 0 && (
        <Section title="Others you know">
          {others.map((other) => (
            <Line
              key={other.name}
              icon={BOND_ICON[other.bond]}
              name={other.name}
              text={`${bondText(other.bond)}.`}
            />
          ))}
        </Section>
      )}
    </>
  );
};
