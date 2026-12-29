import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  NumberInput,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Line, Nothing, sentence } from '../common/dwarf/parts';
import { SkillData, Skills, skillText } from '../common/dwarf/Skills';
import { Steps } from './Steps';

type Dwarf = {
  name: string;
  profession: string;
  skills: Record<string, number>;
};

type Supply = {
  id: string;
  name: string;
  category: string;
  cost: number;
};

type Data = SkillData & {
  points: number;
  max_supply: number;
  professions: string[];
  supplies: Supply[];
  fortress: string;
  public: boolean;
  site: string;
  dwarves: Dwarf[];
  wagon: Record<string, number>;
  skill_points: number;
  supply_points: number;
  left: number;
  templates: string[];
};

const DwarvesTab = () => {
  const { act, data } = useBackend<Data>();
  const [chosen, setChosen] = useState(0);
  const [all, setAll] = useState(false);
  const dwarf = data.dwarves[chosen] || data.dwarves[0];
  if (!dwarf) {
    return null;
  }
  const index = data.dwarves.indexOf(dwarf) + 1;
  return (
    <Box className="Halves">
      <Section title="Your seven dwarves">
        <Box mb={1}>
          All seven come along. You play one of them, players who join take
          others, and the rest work on their own.
        </Box>
        {data.dwarves.map((entry, i) => (
          <button
            key={i}
            type="button"
            className={`Pick${entry === dwarf ? ' Pick--chosen' : ''}`}
            onClick={() => setChosen(i)}
          >
            <span className="Pick__name">
              {entry.name
                ? `${entry.name}, ${entry.profession}`
                : entry.profession}
            </span>
            <span className="Pick__text">
              {skillText(data, entry.skills) || 'No skills yet'}
            </span>
          </button>
        ))}
      </Section>
      <Section title={dwarf.name || dwarf.profession}>
        <LabeledList>
          <LabeledList.Item label="Name">
            <Input
              key={index}
              fluid
              maxLength={32}
              placeholder="Gets a name on arrival"
              value={dwarf.name}
              onBlur={(name) =>
                name !== dwarf.name && act('rename', { dwarf: index, name })
              }
            />
          </LabeledList.Item>
          <LabeledList.Item label="Profession">
            <Dropdown
              fluid
              selected={dwarf.profession}
              options={data.professions}
              onSelected={(profession: string) =>
                act('profession', { dwarf: index, profession })
              }
            />
          </LabeledList.Item>
        </LabeledList>
        <Box mt={1}>
          <Skills
            data={
              all
                ? data
                : {
                    ...data,
                    skills: data.skills.filter(
                      ({ id }) => dwarf.skills[id] > 1,
                    ),
                  }
            }
            known={dwarf.skills}
            left={data.left}
            onLevel={(skill, level) =>
              act('skill', { dwarf: index, skill, level })
            }
          />
          <Button
            mt={1}
            icon={all ? 'chevron-up' : 'plus'}
            onClick={() => setAll(!all)}
          >
            {all ? 'Only the skills this dwarf has' : 'Teach another skill'}
          </Button>
        </Box>
      </Section>
    </Box>
  );
};

const SuppliesTab = () => {
  const { act, data } = useBackend<Data>();
  const categories = Array.from(
    new Set(data.supplies.map((supply) => supply.category)),
  );
  return (
    <Box className="Halves">
      {categories.map((category) => (
        <Section key={category} title={category}>
          {data.supplies
            .filter((supply) => supply.category === category)
            .map(({ id, name, cost }) => (
              <Box key={id} className="Supply">
                <Box className="Supply__name">{name}</Box>
                <Box className="Supply__cost">{cost} each</Box>
                <NumberInput
                  width="4rem"
                  minValue={0}
                  maxValue={data.max_supply}
                  step={1}
                  value={data.wagon[id] || 0}
                  onChange={(count) => act('supply', { id, count })}
                />
              </Box>
            ))}
        </Section>
      ))}
    </Box>
  );
};

const PlansTab = () => {
  const { act, data } = useBackend<Data>();
  const [name, setName] = useState(data.fortress);
  return (
    <Section title="Plans you kept">
      {data.templates.length === 0 && (
        <Nothing>
          Keep a plan to use its dwarves and supplies again for your next wagon.
        </Nothing>
      )}
      {data.templates.map((template) => (
        <Line
          key={template}
          icon="scroll"
          name={template}
          buttons={
            <>
              <Button
                icon="folder-open"
                onClick={() => act('load_template', { name: template })}
              >
                Use it
              </Button>
              <Button.Confirm
                icon="trash"
                tooltip="Throw it away"
                onClick={() => act('delete_template', { name: template })}
              />
            </>
          }
        />
      ))}
      <Box className="Form Fold">
        <Box className="Form__grow">
          <Input
            fluid
            maxLength={32}
            placeholder="A name for this plan"
            value={name}
            onChange={setName}
          />
        </Box>
        <Button
          icon="save"
          disabled={!name.trim()}
          onClick={() => act('save_template', { name })}
        >
          Keep this plan
        </Button>
        <Button.Confirm icon="undo" onClick={() => act('reset')}>
          Back to the balanced plan
        </Button.Confirm>
      </Box>
    </Section>
  );
};

const TABS = [
  ['dwarves', 'Dwarves'],
  ['supplies', 'Supplies and animals'],
  ['plans', 'Plans'],
];

export const EmbarkPage = () => {
  const { act, data } = useBackend<Data>();
  const [tab, setTab] = useState('dwarves');
  return (
    <>
      <Steps now={1} />
      <Section
        title={data.fortress}
        buttons={
          <>
            <Button icon="map" onClick={() => act('another_site')}>
              Another site
            </Button>
            <Button
              icon="check"
              color="good"
              disabled={data.left < 0}
              onClick={() => act('embark')}
            >
              Set out
            </Button>
          </>
        }
      >
        {sentence(data.site)}.{' '}
        {data.public ? 'Anyone' : 'Only players you approve'} may join. The
        wagon is packed and ready: set out now, or change what you like first.
        <Box mt={0.5} bold color={data.left < 0 ? 'bad' : 'good'}>
          {data.left} of {data.points} points left to spend on skills and
          supplies.
        </Box>
      </Section>
      <Tabs>
        {TABS.map(([id, name]) => (
          <Tabs.Tab key={id} selected={tab === id} onClick={() => setTab(id)}>
            {name}
          </Tabs.Tab>
        ))}
      </Tabs>
      {tab === 'dwarves' && <DwarvesTab />}
      {tab === 'supplies' && <SuppliesTab />}
      {tab === 'plans' && <PlansTab />}
    </>
  );
};
