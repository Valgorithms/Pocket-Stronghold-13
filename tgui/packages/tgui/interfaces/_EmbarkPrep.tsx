import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  NumberInput,
  Section,
  Stack,
  Table,
  Tabs,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Dwarf = {
  name: string;
  profession: string;
  skills: Record<string, number>;
};

type Skill = {
  id: string;
  name: string;
};

type Supply = {
  id: string;
  name: string;
  category: string;
  cost: number;
};

type Data = {
  points: number;
  dwarf_count: number;
  max_skill: number;
  max_supply: number;
  skill_levels: string[];
  skill_costs: number[];
  professions: string[];
  skills: Skill[];
  supplies: Supply[];
  fortress: string;
  site: string;
  dwarves: Dwarf[];
  wagon: Record<string, number>;
  skill_points: number;
  supply_points: number;
  left: number;
  templates: string[];
  done: BooleanLike;
};

export const _EmbarkPrep = () => {
  const { act, data } = useBackend<Data>();
  const [tab, setTab] = useState('dwarves');
  return (
    <Window theme="dwarf" width={760} height={640}>
      <Window.Content scrollable>
        <Section
          title={`Embark: ${data.fortress}`}
          buttons={
            <>
              <Button
                icon="play"
                disabled={data.done}
                tooltip="Leave now with the balanced wagon"
                onClick={() => act('play_now')}
              >
                Play Now
              </Button>
              <Button
                icon="check"
                color="good"
                disabled={data.done || data.left < 0}
                onClick={() => act('embark')}
              >
                Embark
              </Button>
            </>
          }
        >
          <Box mb={1}>{data.site}</Box>
          <Box bold color={data.left < 0 ? 'bad' : 'good'}>
            Embark points left: {data.left} of {data.points} (skills{' '}
            {data.skill_points}, supplies {data.supply_points})
          </Box>
        </Section>
        <Tabs>
          <Tabs.Tab
            selected={tab === 'dwarves'}
            onClick={() => setTab('dwarves')}
          >
            Dwarves
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'supplies'}
            onClick={() => setTab('supplies')}
          >
            Supplies
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'templates'}
            onClick={() => setTab('templates')}
          >
            Templates
          </Tabs.Tab>
        </Tabs>
        {tab === 'dwarves' && <DwarvesTab />}
        {tab === 'supplies' && <SuppliesTab />}
        {tab === 'templates' && <TemplatesTab />}
      </Window.Content>
    </Window>
  );
};

const DwarvesTab = () => {
  const { data } = useBackend<Data>();
  return (
    <>
      <NoticeBox info>
        Each dwarf sleeps beside the wagon until a player claims one. A blank
        name gets a random dwarf name.
      </NoticeBox>
      {data.dwarves.map((dwarf, index) => (
        <DwarfCard key={index} dwarf={dwarf} index={index + 1} />
      ))}
    </>
  );
};

const DwarfCard = (props: { dwarf: Dwarf; index: number }) => {
  const { act, data } = useBackend<Data>();
  const { dwarf, index } = props;
  return (
    <Section title={`Dwarf ${index}: ${dwarf.name || 'random name'}`}>
      <Stack mb={1}>
        <Stack.Item>
          <Input
            width="180px"
            maxLength={32}
            placeholder="Random name"
            value={dwarf.name}
            onChange={(_, value) =>
              act('rename', { dwarf: index, name: value })
            }
          />
        </Stack.Item>
        <Stack.Item>
          <Dropdown
            width="160px"
            selected={dwarf.profession}
            options={data.professions}
            onSelected={(value: string) =>
              act('profession', { dwarf: index, profession: value })
            }
          />
        </Stack.Item>
      </Stack>
      <Table>
        {data.skills.map((skill) => {
          const level = dwarf.skills[skill.id] || 1;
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
                      act('skill', {
                        dwarf: index,
                        skill: skill.id,
                        level: i + 1,
                      })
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
  );
};

const SuppliesTab = () => {
  const { act, data } = useBackend<Data>();
  const categories = Array.from(
    new Set(data.supplies.map((supply) => supply.category)),
  );
  return (
    <>
      {categories.map((category) => (
        <Section key={category} title={category}>
          <Table>
            <Table.Row header>
              <Table.Cell>Item</Table.Cell>
              <Table.Cell collapsing>Cost</Table.Cell>
              <Table.Cell collapsing>In the wagon</Table.Cell>
            </Table.Row>
            {data.supplies
              .filter((supply) => supply.category === category)
              .map((supply) => (
                <Table.Row key={supply.id} className="candystripe">
                  <Table.Cell>{supply.name}</Table.Cell>
                  <Table.Cell collapsing>{supply.cost}</Table.Cell>
                  <Table.Cell collapsing>
                    <NumberInput
                      width="50px"
                      minValue={0}
                      maxValue={data.max_supply}
                      step={1}
                      value={data.wagon[supply.id] || 0}
                      onChange={(value) =>
                        act('supply', { id: supply.id, count: value })
                      }
                    />
                  </Table.Cell>
                </Table.Row>
              ))}
          </Table>
        </Section>
      ))}
    </>
  );
};

const TemplatesTab = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Section
      title="Templates"
      buttons={
        <>
          <Button icon="undo" onClick={() => act('reset')}>
            Balanced plan
          </Button>
          <Button icon="save" onClick={() => act('save_template')}>
            Keep this plan
          </Button>
        </>
      }
    >
      {data.templates.length === 0 && (
        <Box color="label">No templates kept yet.</Box>
      )}
      <Table>
        {data.templates.map((name) => (
          <Table.Row key={name} className="candystripe">
            <Table.Cell>{name}</Table.Cell>
            <Table.Cell collapsing>
              <Button
                icon="folder-open"
                onClick={() => act('load_template', { name })}
              >
                Load
              </Button>
              <Button.Confirm
                icon="trash"
                color="bad"
                onClick={() => act('delete_template', { name })}
              >
                Delete
              </Button.Confirm>
            </Table.Cell>
          </Table.Row>
        ))}
      </Table>
    </Section>
  );
};
