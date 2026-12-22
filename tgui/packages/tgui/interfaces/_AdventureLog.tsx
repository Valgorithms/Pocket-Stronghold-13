import {
  Box,
  Button,
  LabeledList,
  ProgressBar,
  Section,
  Table,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';
import { capitalize } from 'tgui-core/string';

import { useBackend } from '../backend';
import { Window } from '../layouts';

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
  quests: {
    id: string;
    text: string;
    state: string;
    home: string;
    coin: number;
  }[];
  may_lead: BooleanLike;
  set_out_refusal: string | null;
  can_retire: BooleanLike;
};

export const _AdventureLog = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Window theme="dwarf" width={520} height={520}>
      <Window.Content scrollable>
        <Section
          title={capitalize(data.place)}
          buttons={
            <>
              {!!data.can_retire && (
                <Button icon="home" onClick={() => act('retire')}>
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
          <LabeledList>
            <LabeledList.Item label="Here">
              {capitalize(data.about)}
            </LabeledList.Item>
            <LabeledList.Item label="Date">{data.date}</LabeledList.Item>
            <LabeledList.Item label="Purse">{data.coin} coins</LabeledList.Item>
            <LabeledList.Item label="Renown">{data.renown}</LabeledList.Item>
            {data.foes > 0 && (
              <LabeledList.Item label="Foes about">
                {data.foes}
              </LabeledList.Item>
            )}
          </LabeledList>
        </Section>
        <Section title="The party">
          <Table>
            {data.members.map((member) => (
              <Table.Row key={member.name} className="candystripe">
                <Table.Cell>
                  {member.name}, {member.trade}
                </Table.Cell>
                <Table.Cell color="label">
                  {member.player
                    ? member.played
                      ? member.player
                      : `${member.player} (away)`
                    : ''}
                </Table.Cell>
                <Table.Cell width="120px">
                  <ProgressBar
                    value={member.health}
                    minValue={0}
                    maxValue={100}
                    ranges={{
                      good: [70, Infinity],
                      average: [35, 70],
                      bad: [-Infinity, 35],
                    }}
                  >
                    {member.health}%
                  </ProgressBar>
                </Table.Cell>
              </Table.Row>
            ))}
          </Table>
        </Section>
        <Section title="Quests">
          {data.quests.length === 0 && (
            <Box color="label">
              None yet. The leader of a settlement knows who needs help.
            </Box>
          )}
          {data.quests.map((quest) => (
            <Box key={quest.id} mb={1}>
              {quest.text}
              <Box color={quest.state === 'done' ? 'good' : 'label'}>
                {quest.state === 'done'
                  ? `Done. ${quest.home} owes you ${quest.coin} coins.`
                  : `Pays ${quest.coin} coins.`}
              </Box>
            </Box>
          ))}
        </Section>
      </Window.Content>
    </Window>
  );
};
