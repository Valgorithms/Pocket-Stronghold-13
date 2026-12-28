import { Button, Section } from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import {
  amount,
  Chip,
  Line,
  Meter,
  Nothing,
  plural,
  sentence,
  Tile,
  Tiles,
} from './common/dwarf/parts';

type Data = {
  place: string;
  about: string;
  date: string;
  coin: number;
  renown: number;
  foes: number;
  members: {
    name: string;
    trade: string;
    player: string | null;
    health: number;
    played: BooleanLike;
  }[];
  animals: { name: string; owner: string | null; health: number }[];
  quests: {
    id: string;
    text: string;
    state: string;
    home: string;
    coin: number;
    note: string | null;
  }[];
  may_lead: BooleanLike;
  set_out_refusal: string | null;
  can_retire: BooleanLike;
};

/** Where the party is, who is in it and what it has promised. */
export const _AdventureLog = () => {
  const { act, data } = useBackend<Data>();
  const { members = [], animals = [], quests = [] } = data;
  return (
    <Window theme="dwarf" width={560} height={600}>
      <Window.Content scrollable>
        <Section
          title={sentence(data.place)}
          buttons={
            <>
              {!!data.can_retire && (
                <Button
                  icon="home"
                  tooltip="Stay in this place for good and leave the party"
                  onClick={() => act('retire')}
                >
                  Settle down
                </Button>
              )}
              {!!data.may_lead && (
                <Button.Confirm
                  icon="hiking"
                  color="good"
                  disabled={!!data.set_out_refusal}
                  tooltip={
                    data.set_out_refusal ||
                    'Save this place, go back to the lobby and pick where to go next'
                  }
                  onClick={() => act('set_out')}
                >
                  Set out
                </Button.Confirm>
              )}
            </>
          }
        >
          <Line
            icon="map-marker-alt"
            name={sentence(data.about)}
            text={data.date}
            buttons={
              data.foes > 0 && (
                <Chip tone="bad">{plural(data.foes, 'foe')} about</Chip>
              )
            }
          />
        </Section>
        <Tiles>
          <Tile value={amount(data.coin)} label="coins in the purse" />
          <Tile value={amount(data.renown)} label="renown" />
        </Tiles>
        <Section title="The party">
          {members.map((member) => (
            <Line
              key={member.name}
              icon="user"
              name={`${member.name}, ${member.trade}`}
              text={
                member.player
                  ? `Played by ${member.player}${member.played ? '' : ', who is away'}`
                  : undefined
              }
            >
              <Meter label="Health" value={member.health} goal={100} />
            </Line>
          ))}
        </Section>
        {animals.length > 0 && (
          <Section title="Animals">
            {animals.map((animal, i) => (
              <Line
                key={i}
                icon="paw"
                name={sentence(animal.name)}
                text={animal.owner ? `Follows ${animal.owner}` : undefined}
              >
                <Meter label="Health" value={animal.health} goal={100} />
              </Line>
            ))}
          </Section>
        )}
        <Section title="Quests">
          {!quests.length && (
            <Nothing>
              None yet. The leader of a settlement knows who needs help.
            </Nothing>
          )}
          {quests.map((quest) => (
            <Line
              key={quest.id}
              icon="scroll"
              name={quest.text}
              text={
                quest.state === 'done'
                  ? `${quest.home} owes you ${plural(quest.coin, 'coin')}.`
                  : `Pays ${plural(quest.coin, 'coin')}.${quest.note ? ` ${quest.note}` : ''}`
              }
              buttons={quest.state === 'done' && <Chip tone="good">done</Chip>}
            />
          ))}
        </Section>
      </Window.Content>
    </Window>
  );
};
