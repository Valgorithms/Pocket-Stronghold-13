import {
  Box,
  Button,
  NoticeBox,
  ProgressBar,
  Section,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Chip, Line, Nothing, plural, sentence } from './common/dwarf/parts';

type Choice = { id: string; name: string; about: string };

type Soldier = {
  name: string;
  you: BooleanLike;
  wounds: number;
  down: BooleanLike;
  dead: BooleanLike;
  ran: BooleanLike;
};

type Captive = {
  minutes: number;
  wait: number;
  chance: number;
  wounds: number;
};

type Data = {
  site?: string;
  purpose?: string;
  state?: string;
  minutes?: number;
  arrives?: number | null;
  party?: Soldier[];
  goods?: number;
  story?: string[];
  doing?: string;
  ask?: { text: string; choices: Choice[]; seconds: number } | null;
  waiting?: BooleanLike;
  captive?: Captive;
};

const DOINGS = [
  {
    id: 'rest',
    name: 'Rest when they rest',
    icon: 'bed',
    about: 'Your wounds heal a little.',
  },
  {
    id: 'practise',
    name: 'Practise with your weapon',
    icon: 'fist-raised',
    about: 'You gain experience with it.',
  },
  {
    id: 'scout',
    name: 'Scout along the road',
    icon: 'binoculars',
    about: 'You gain experience in ambushing.',
  },
];

const woundColor = (wounds: number) =>
  wounds >= 70 ? 'bad' : wounds >= 35 ? 'average' : 'good';

const Wounds = (props: { wounds: number }) => (
  <ProgressBar
    value={props.wounds / 100}
    color={woundColor(props.wounds)}
    width="10rem"
  >
    {props.wounds > 0 ? `wounds ${props.wounds}%` : 'unhurt'}
  </ProgressBar>
);

const CaptiveView = (props: { site: string; captive: Captive }) => {
  const { act } = useBackend<Data>();
  const { site, captive } = props;
  return (
    <Section title={`Captive in ${site}`}>
      <Line
        icon="lock"
        name={`They have held you for ${plural(captive.minutes, 'minute')}.`}
        text="A squad can come and free you."
        buttons={<Wounds wounds={captive.wounds} />}
      />
      <Line
        icon="running"
        name="Slip away"
        text={`The chance is ${captive.chance} in 100, and better each time you try. If they catch you, they beat you.`}
        buttons={
          <Button
            icon="running"
            disabled={captive.wait > 0}
            onClick={() => act('slip')}
          >
            {captive.wait > 0
              ? `In ${plural(captive.wait, 'minute')}`
              : 'Try it now'}
          </Button>
        }
      />
      <Line
        icon="user-slash"
        name="Give this dwarf up"
        text="The dwarf stays a captive and is no longer yours. You can come back to the fortress as another."
        buttons={
          <Button.Confirm
            icon="user-slash"
            confirmContent="Give them up for good?"
            onClick={() => act('give_up')}
          >
            Give up
          </Button.Confirm>
        }
      />
    </Section>
  );
};

const whereText = (data: Data) => {
  switch (data.state) {
    case 'outbound':
      return `On the way to ${data.site} ${data.purpose}. You arrive in about ${plural(data.arrives || 0, 'minute')}.`;
    case 'there':
      return `At ${data.site}. The way home takes about ${plural(data.minutes || 0, 'minute')}.`;
  }
  return `On the way home from ${data.site}. You are there in about ${plural(data.minutes || 0, 'minute')}.`;
};

/** What a player who marches along with a squad sees and decides (marching.dm). */
export const _March = () => {
  const { act, data } = useBackend<Data>();
  const { party = [], story = [], ask, captive, doing, state, goods } = data;
  const lines = story.slice(-14).reverse();
  return (
    <Window theme="dwarf" width={520} height={640}>
      <Window.Content scrollable>
        {!!captive && <CaptiveView site={data.site || ''} captive={captive} />}
        {!captive && (
          <>
            <NoticeBox info>{whereText(data)}</NoticeBox>
            {!!ask && (
              <Section
                title={ask.text}
                buttons={
                  <Chip tone="quiet">
                    {plural(ask.seconds, 'second')} to answer
                  </Chip>
                }
              >
                {ask.choices.map((choice) => (
                  <Line
                    key={choice.id}
                    name={choice.name}
                    text={choice.about}
                    buttons={
                      <Button
                        icon="check"
                        onClick={() => act('answer', { choice: choice.id })}
                      >
                        Do it
                      </Button>
                    }
                  />
                ))}
              </Section>
            )}
            {!!data.waiting && (
              <Section>
                <Nothing>The others make up their minds.</Nothing>
              </Section>
            )}
            {!ask && state !== 'there' && (
              <Section
                title="On the road"
                buttons={
                  state === 'outbound' && (
                    <Button.Confirm
                      icon="undo"
                      confirmContent="Leave the squad?"
                      onClick={() => act('turn_back')}
                    >
                      Turn back alone
                    </Button.Confirm>
                  )
                }
              >
                <Box className="Choices">
                  {DOINGS.map((entry) => (
                    <Button
                      key={entry.id}
                      icon={entry.icon}
                      selected={doing === entry.id}
                      tooltip={entry.about}
                      onClick={() => act('doing', { doing: entry.id })}
                    >
                      {entry.name}
                    </Button>
                  ))}
                </Box>
              </Section>
            )}
            <Section title="What happened">
              {lines.length === 0 && <Nothing>Nothing yet.</Nothing>}
              {lines.map((line, index) => (
                <Box
                  key={`${story.length - index}`}
                  mb={0.5}
                  color={index === 0 ? undefined : 'label'}
                >
                  {line}
                </Box>
              ))}
            </Section>
            <Section
              title="The squad"
              buttons={!!goods && <Chip>{plural(goods, 'thing')} to carry</Chip>}
            >
              {party.map((soldier, index) => (
                <Line
                  key={`${index} ${soldier.name}`}
                  icon={soldier.dead ? 'skull' : 'user'}
                  name={
                    <>
                      {sentence(soldier.name)}
                      {!!soldier.you && <Chip tone="good">you</Chip>}
                      {!!soldier.dead && <Chip tone="bad">dead</Chip>}
                      {!soldier.dead && !!soldier.down && (
                        <Chip tone="bad">on the ground</Chip>
                      )}
                      {!!soldier.ran && <Chip tone="quiet">ran</Chip>}
                    </>
                  }
                  buttons={!soldier.dead && <Wounds wounds={soldier.wounds} />}
                />
              ))}
            </Section>
          </>
        )}
      </Window.Content>
    </Window>
  );
};
