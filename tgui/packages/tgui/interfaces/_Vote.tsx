import { useState } from 'react';
import {
  Box,
  Button,
  Input,
  NoticeBox,
  Section,
  TextArea,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Line, Nothing, plural, sentence } from './common/dwarf/parts';

type Data = {
  mode: string | null;
  question: string | null;
  choices: { name: string; votes: number }[];
  selected_choice: number | null;
  time_remaining: number;
  voting: string[];
  lower_admin: BooleanLike;
  upper_admin: BooleanLike;
  allow_vote_map: BooleanLike;
  allow_vote_mode: BooleanLike;
  allow_vote_restart: BooleanLike;
};

const Running = () => {
  const { act, data } = useBackend<Data>();
  const { mode, question, choices = [], selected_choice, voting = [] } = data;
  const all = choices.reduce((sum, choice) => sum + choice.votes, 0);
  return (
    <Section
      title={sentence(question || mode || '')}
      buttons={
        !!data.lower_admin && (
          <Button.Confirm icon="times" onClick={() => act('cancel')}>
            Call it off
          </Button.Confirm>
        )
      }
    >
      {choices.map((choice, i) => {
        const mine = selected_choice === i + 1;
        return (
          <button
            key={choice.name}
            type="button"
            className={`Ballot${mine ? ' Ballot--mine' : ''}`}
            onClick={() => act('vote', { index: i + 1 })}
          >
            <span
              className="Ballot__part"
              style={{ width: `${all ? (choice.votes / all) * 100 : 0}%` }}
            />
            <span className="Ballot__name">{sentence(choice.name)}</span>
            <span className="Ballot__votes">
              {mine ? 'your vote, ' : ''}
              {plural(choice.votes, 'vote')}
            </span>
          </button>
        );
      })}
      <Box className="Depot__hint">
        {plural(data.time_remaining || 0, 'second')} left. You can change your
        vote until then.
        {!!data.lower_admin &&
          !!voting.length &&
          ` Looking at it: ${voting.join(', ')}.`}
      </Box>
    </Section>
  );
};

const KINDS = [
  ['map', 'Next map', 'map', 'Which map comes next.'],
  ['restart', 'New round', 'redo', 'Whether to end this round now.'],
  ['gamemode', 'Kind of round', 'dice', 'Which kind of round comes next.'],
] as const;

const ALLOWED = {
  map: 'allow_vote_map',
  restart: 'allow_vote_restart',
  gamemode: 'allow_vote_mode',
} as const;

const OwnVote = () => {
  const { act } = useBackend<Data>();
  const [question, setQuestion] = useState('');
  const [answers, setAnswers] = useState('');
  const options = answers
    .split('\n')
    .map((line) => line.trim())
    .filter(Boolean);
  return (
    <Section title="Ask something else">
      <Input
        fluid
        placeholder="The question"
        value={question}
        onChange={setQuestion}
      />
      <TextArea
        fluid
        mt={1}
        height="6rem"
        placeholder="The answers, each on a line of its own, ten at most"
        value={answers}
        onChange={setAnswers}
      />
      <Button
        mt={1}
        icon="vote-yea"
        disabled={!question.trim() || options.length < 2}
        onClick={() => act('custom', { question, options })}
      >
        Start the vote
      </Button>
    </Section>
  );
};

const Starting = () => {
  const { act, data } = useBackend<Data>();
  const { lower_admin, upper_admin } = data;
  return (
    <>
      <Section title="Start a vote">
        {KINDS.map(([id, name, icon, text]) => {
          const allowed = !!data[ALLOWED[id]];
          return (
            <Line
              key={id}
              icon={icon}
              name={name}
              text={allowed ? text : 'Only admins may start this one.'}
              buttons={
                <>
                  {!!upper_admin && (
                    <Button
                      tooltip="Whether players may start it"
                      onClick={() => act(`toggle_${id}`)}
                    >
                      {allowed ? 'Open to all' : 'Admins only'}
                    </Button>
                  )}
                  <Button
                    icon="vote-yea"
                    disabled={!allowed && !lower_admin}
                    onClick={() => act(id)}
                  >
                    Start
                  </Button>
                </>
              }
            />
          );
        })}
      </Section>
      {!!lower_admin && <OwnVote />}
    </>
  );
};

/** The vote that runs, or the ones that can be started. */
export const _Vote = () => {
  const { data } = useBackend<Data>();
  return (
    <Window theme="dwarf" width={520} height={560}>
      <Window.Content scrollable>
        {data.mode ? (
          <Running />
        ) : (
          <>
            <NoticeBox>No vote is running.</NoticeBox>
            <Starting />
          </>
        )}
        {!!data.mode && !data.choices?.length && (
          <Nothing>There is nothing to pick from.</Nothing>
        )}
      </Window.Content>
    </Window>
  );
};
