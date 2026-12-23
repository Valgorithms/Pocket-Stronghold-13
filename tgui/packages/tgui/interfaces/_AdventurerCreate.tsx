import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  Section,
  Table,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';
import { capitalize } from 'tgui-core/string';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Data = {
  skills: { id: string; name: string }[];
  skill_levels: string[];
  skill_costs: number[];
  races: string[];
  backgrounds: { id: string; name: string; points: number; about: string }[];
  name: string;
  race: string;
  gender: string;
  background: string;
  profession: string;
  known: Record<string, number>;
  trades: { id: string; name: string }[];
  left: number;
  saved: BooleanLike;
};

export const _AdventurerCreate = () => {
  const { act, data } = useBackend<Data>();
  const background = data.backgrounds.find((b) => b.id === data.background);
  return (
    <Window theme="dwarf" width={640} height={680}>
      <Window.Content scrollable>
        <Section
          title={data.name || 'Your adventurer'}
          buttons={
            <Button
              icon="save"
              color="good"
              disabled={!!data.saved || data.left < 0}
              onClick={() => act('save')}
            >
              {data.saved ? 'Saved' : 'Save'}
            </Button>
          }
        >
          <LabeledList>
            <LabeledList.Item label="Name">
              <Input
                width="220px"
                maxLength={32}
                placeholder="Random name"
                value={data.name}
                onBlur={(value) => act('name', { value })}
              />
            </LabeledList.Item>
            <LabeledList.Item label="People">
              {data.races.map((race) => (
                <Button
                  key={race}
                  selected={data.race === race}
                  onClick={() => act('race', { value: race })}
                >
                  {capitalize(race)}
                </Button>
              ))}
            </LabeledList.Item>
            <LabeledList.Item label="Body">
              {['female', 'male'].map((gender) => (
                <Button
                  key={gender}
                  selected={data.gender === gender}
                  onClick={() => act('gender', { value: gender })}
                >
                  {capitalize(gender)}
                </Button>
              ))}
            </LabeledList.Item>
            <LabeledList.Item label="Background">
              {data.backgrounds.map((b) => (
                <Button
                  key={b.id}
                  selected={data.background === b.id}
                  tooltip={`${b.points} points for skills`}
                  onClick={() => act('background', { value: b.id })}
                >
                  {b.name}
                </Button>
              ))}
              <Box color="label">{background?.about}</Box>
            </LabeledList.Item>
            <LabeledList.Item label="Trade">
              <Dropdown
                width="220px"
                selected={data.profession}
                displayText={
                  data.trades.find((trade) => trade.id === data.profession)
                    ?.name || data.profession
                }
                options={data.trades.map((trade) => ({
                  value: trade.id,
                  displayText: trade.name,
                }))}
                onSelected={(value: string) => act('profession', { value })}
              />
              <Box color="label">
                Your trade sets the clothes and gear you start with.
              </Box>
            </LabeledList.Item>
          </LabeledList>
        </Section>
        <Section
          title="Skills"
          buttons={
            <Box bold color={data.left < 0 ? 'bad' : 'good'}>
              Points left: {data.left}
            </Box>
          }
        >
          <Table>
            {data.skills.map((skill) => {
              const level = data.known[skill.id] || 1;
              return (
                <Table.Row key={skill.id} className="candystripe">
                  <Table.Cell width="120px">{skill.name}</Table.Cell>
                  {data.skill_levels.map((label, i) => (
                    <Table.Cell key={label} collapsing>
                      <Button
                        compact
                        selected={level === i + 1}
                        tooltip={`${data.skill_costs[i]} points`}
                        onClick={() =>
                          act('skill', { skill: skill.id, value: i + 1 })
                        }
                      >
                        {label}
                      </Button>
                    </Table.Cell>
                  ))}
                </Table.Row>
              );
            })}
          </Table>
        </Section>
      </Window.Content>
    </Window>
  );
};
