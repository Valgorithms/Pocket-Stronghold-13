import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  NoticeBox,
  Section,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Line, Nothing, plural, sentence } from '../common/dwarf/parts';
import { SkillData, Skills } from '../common/dwarf/Skills';
import { Fortress, Legends, Tile, WorldData } from '../common/WorldCanvas';
import { FortressButton, rowText } from './FortressLine';
import { FortressRow } from './types';
import { WorldPicture } from './World';

type Adventurer = {
  name: string;
  /** Who they are in one line, as last kept. */
  text: string;
  race: string;
  gender: string;
  background: string;
  profession: string;
  known: Record<string, number>;
  trades: { id: string; name: string }[];
  left: number;
  saved: boolean;
};

type Quest = Tile & {
  text: string;
  done: boolean;
  place: string;
};

type Panel = Tile & {
  description: string;
  about: string | null;
  days: number | null;
  /** Everybody in the party has a horse. */
  mounted: boolean;
  refusal: string | null;
  told: string[];
  evil_land?: string[];
};

type Journey = {
  /** The adventure on the road, or null while a new one begins. */
  travelling: string | null;
  here: (Tile & { name: string }) | null;
  coin: number;
  fortresses: Fortress[];
  quests: Quest[];
  selected: Panel | null;
};

type Adventure = FortressRow & {
  party: string[];
  renown: number;
  lost_world: boolean;
};

type Data = SkillData & {
  map: WorldData | null;
  races: string[];
  backgrounds: { id: string; name: string; points: number; about: string }[];
  adventurer: Adventurer;
  adventures: Adventure[];
  journey: Journey | null;
  begin_refusal: string | null;
  suggestion: string;
};

const AdventureLine = (props: { adventure: Adventure }) => {
  const { act } = useBackend();
  const { adventure } = props;
  const { id } = adventure;
  return (
    <Line
      icon="hiking"
      name={adventure.name}
      text={
        adventure.lost_world
          ? 'The world it walked is gone. End it to begin another.'
          : `${sentence(rowText(adventure))}. ${adventure.party.join(', ')}. Renown ${adventure.renown}.`
      }
      buttons={
        <>
          {!adventure.lost_world && adventure.action !== 'travel' && (
            <FortressButton row={adventure} />
          )}
          <Button
            icon="info-circle"
            tooltip="Its players and its settings"
            onClick={() => act('open', { id })}
          >
            More
          </Button>
          {!!adventure.mine && (
            <Button.Confirm
              icon="times"
              color="bad"
              confirmContent="End it for good?"
              tooltip="Its party and everything they carry are gone for good"
              onClick={() => act('end', { id })}
            >
              End it
            </Button.Confirm>
          )}
        </>
      }
    />
  );
};

const PlacePanel = (props: { journey: Journey }) => {
  const { act, data } = useBackend<Data>();
  const [name, setName] = useState(data.suggestion);
  const { selected: panel, travelling } = props.journey;
  if (!panel) {
    return (
      <Section title="The place">
        <Nothing>
          {travelling
            ? 'Click a place on the map to see how far it is.'
            : 'Click the settlement your adventure begins in. Yellow dots are dwarves, white dots humans and green dots elves.'}
        </Nothing>
      </Section>
    );
  }
  const refusal = panel.refusal || (travelling ? null : data.begin_refusal);
  return (
    <Section title={sentence(panel.description)}>
      {!!panel.about && <NoticeBox info>{panel.about}</NoticeBox>}
      {!!panel.evil_land?.length && (
        <NoticeBox danger>{panel.evil_land.join(' ')}</NoticeBox>
      )}
      {refusal ? (
        <Box color="average">{refusal}</Box>
      ) : travelling ? (
        <Button
          fluid
          icon="hiking"
          color="good"
          textAlign="center"
          onClick={() => act('travel')}
        >
          {panel.mounted ? 'Ride' : 'Travel'} here
          {panel.days ? `, ${plural(panel.days, 'day')}` : ''}
        </Button>
      ) : (
        <Box className="Form">
          <Box className="Form__grow">
            <Input
              fluid
              maxLength={32}
              placeholder="A name for your band"
              value={name}
              onChange={setName}
            />
          </Box>
          <Button
            icon="hiking"
            color="good"
            disabled={!name.trim()}
            onClick={() => act('begin', { name })}
          >
            Begin here
          </Button>
        </Box>
      )}
      {panel.told.length > 0 && (
        <Box className="Fold">
          {panel.told.map((line) => (
            <Line key={line} name={line} />
          ))}
        </Box>
      )}
    </Section>
  );
};

const RoadTab = () => {
  const { act, data } = useBackend<Data>();
  const [legends, setLegends] = useState(false);
  const { journey, map } = data;
  if (!journey || !map) {
    return (
      <Nothing>
        The world is still being made. It shows up here in a moment.
      </Nothing>
    );
  }
  const select = (x: number, y: number) => act('select', { x, y });
  const { here } = journey;
  return (
    <Box className="Atlas">
      <WorldPicture
        map={map}
        fortresses={journey.fortresses}
        marked={here ? [here] : []}
        selected={journey.selected}
        onSelect={select}
      />
      <Box className="Atlas__side">
        {!!here && (
          <Section
            title="On the road"
            buttons={
              <Button icon="map-marker" onClick={() => select(here.x, here.y)}>
                Show
              </Button>
            }
          >
            {journey.travelling} is in {here.name} with{' '}
            {plural(journey.coin, 'coin')}. Click where it goes next.
          </Section>
        )}
        <PlacePanel journey={journey} />
        {journey.quests.length > 0 && (
          <Section title="Quests">
            {journey.quests.map((quest) => (
              <Line
                key={quest.text}
                icon={quest.done ? 'check' : 'scroll'}
                name={quest.text}
                text={
                  quest.done
                    ? `Done. The reward waits in ${quest.place}.`
                    : quest.place
                }
                buttons={
                  <Button
                    icon="map-marker"
                    tooltip={`Show ${quest.place}`}
                    onClick={() => select(quest.x, quest.y)}
                  />
                }
              />
            ))}
          </Section>
        )}
        <Section
          title="Legends"
          buttons={
            <Button
              icon={legends ? 'chevron-up' : 'chevron-down'}
              onClick={() => setLegends(!legends)}
            >
              {legends ? 'Close' : 'Read'}
            </Button>
          }
        >
          {legends ? (
            <Legends world={map} onSelect={select} />
          ) : (
            `${map.years} years of ${map.name}.`
          )}
        </Section>
      </Box>
    </Box>
  );
};

const AdventurerTab = () => {
  const { act, data } = useBackend<Data>();
  const { adventurer } = data;
  const set = (part: string, value: string | number, skill?: string) =>
    act('adventurer', { part, value, skill });
  const background = data.backgrounds.find(
    (entry) => entry.id === adventurer.background,
  );
  return (
    <Box className="Halves">
      <Section
        title={adventurer.name || 'An adventurer of any name'}
        buttons={
          <Button
            icon="save"
            color="good"
            disabled={adventurer.saved || adventurer.left < 0}
            onClick={() => act('keep_adventurer')}
          >
            {adventurer.saved ? 'Kept' : 'Keep'}
          </Button>
        }
      >
        <LabeledList>
          <LabeledList.Item label="Name">
            <Input
              fluid
              maxLength={32}
              placeholder="Any name"
              value={adventurer.name}
              onBlur={(name) => name !== adventurer.name && set('name', name)}
            />
          </LabeledList.Item>
          <LabeledList.Item label="People">
            <Box className="Choices">
              {data.races.map((race) => (
                <Button
                  key={race}
                  selected={adventurer.race === race}
                  onClick={() => set('race', race)}
                >
                  {sentence(race)}
                </Button>
              ))}
            </Box>
          </LabeledList.Item>
          <LabeledList.Item label="Body">
            <Box className="Choices">
              {['female', 'male'].map((gender) => (
                <Button
                  key={gender}
                  selected={adventurer.gender === gender}
                  onClick={() => set('gender', gender)}
                >
                  {sentence(gender)}
                </Button>
              ))}
            </Box>
          </LabeledList.Item>
          <LabeledList.Item label="Background">
            <Box className="Choices">
              {data.backgrounds.map((entry) => (
                <Button
                  key={entry.id}
                  selected={adventurer.background === entry.id}
                  tooltip={`${entry.points} points for skills`}
                  onClick={() => set('background', entry.id)}
                >
                  {entry.name}
                </Button>
              ))}
            </Box>
            <Box mt={0.5} color="label">
              {background?.about}
            </Box>
          </LabeledList.Item>
          <LabeledList.Item label="Trade">
            <Dropdown
              fluid
              selected={adventurer.profession}
              displayText={
                adventurer.trades.find(
                  (trade) => trade.id === adventurer.profession,
                )?.name || adventurer.profession
              }
              options={adventurer.trades.map((trade) => ({
                value: trade.id,
                displayText: trade.name,
              }))}
              onSelected={(value: string) => set('profession', value)}
            />
            <Box mt={0.5} color="label">
              It sets the clothes and gear you start with.
            </Box>
          </LabeledList.Item>
        </LabeledList>
      </Section>
      <Section
        title="Skills"
        buttons={
          <Box bold color={adventurer.left < 0 ? 'bad' : 'good'}>
            {adventurer.left} points left
          </Box>
        }
      >
        <Skills
          data={data}
          known={adventurer.known}
          left={adventurer.left}
          onLevel={(skill, level) => set('skill', level, skill)}
        />
      </Section>
    </Box>
  );
};

export const AdventurePage = () => {
  const { data } = useBackend<Data>();
  const [tab, setTab] = useState('road');
  return (
    <>
      {data.adventures.length > 0 && (
        <Section title="Your adventures">
          {data.adventures.map((adventure) => (
            <AdventureLine key={adventure.id} adventure={adventure} />
          ))}
        </Section>
      )}
      <Tabs>
        <Tabs.Tab selected={tab === 'road'} onClick={() => setTab('road')}>
          {data.journey?.travelling ? 'The road' : 'Begin an adventure'}
        </Tabs.Tab>
        <Tabs.Tab
          selected={tab === 'adventurer'}
          onClick={() => setTab('adventurer')}
        >
          Your adventurer: {data.adventurer.text}
          {data.adventurer.saved ? '' : ' (not kept yet)'}
        </Tabs.Tab>
      </Tabs>
      {tab === 'road' ? <RoadTab /> : <AdventurerTab />}
    </>
  );
};
