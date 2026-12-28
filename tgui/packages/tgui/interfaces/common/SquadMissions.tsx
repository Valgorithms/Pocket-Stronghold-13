import { useState } from 'react';
import {
  Box,
  Button,
  NoticeBox,
  NumberInput,
  Section,
} from 'tgui-core/components';

import { Chip, Line, plural, sentence } from './dwarf/parts';

/** Who of a squad can go, and how strong they are (mission_strength() in missions.dm). */
export type SquadMission = {
  on_mission: boolean;
  going: number;
  volunteers?: number;
  blows: number;
  lasts: number;
};

type Away = {
  id?: string;
  squad: string;
  site: string;
  kind: string;
  state: string;
  names: string[];
  minutes: number | null;
  march?: string | null;
};

type Kind = {
  kind: string;
  about: string;
  refusal: string | null;
};

type Site = {
  name: string;
  about: string;
  race: string;
  minutes: number;
  guards: number;
  watch: number;
  first: number;
  everybody: number;
  ours?: boolean;
  hostile: boolean;
  quiet: boolean;
  kinds: Kind[];
  captives: string[];
  goods: string[];
};

type Holding = {
  name: string;
  about: string;
  people: { key: string; name: string; wounded: boolean }[];
  need: number;
  sends: string;
  levies: string[];
  goods: number;
  levy_minutes: number;
  mood: string;
  rises: boolean;
  change: number;
  threat: { count: number; minutes: number } | null;
};

export type MissionData = {
  missions?: Away[];
  marching?: boolean;
  holdings?: Holding[];
  mission_reports?: { title: string; lines: string[] }[];
  mission_sites?: Site[];
};

type MissionSquad = {
  id: string;
  name: string;
  mission?: SquadMission | null;
};

type Kinds = Record<string, { name: string; icon: string }>;

const KINDS: Kinds = {
  raid: { name: 'Raid', icon: 'mask' },
  attack: { name: 'Attack', icon: 'fist-raised' },
  rescue: { name: 'Free captives', icon: 'lock-open' },
  recover: { name: 'Recover treasure', icon: 'gem' },
  tribute: { name: 'Demand tribute', icon: 'coins' },
  conquer: { name: 'Conquer', icon: 'flag' },
  raze: { name: 'Burn it down', icon: 'fire' },
  garrison: { name: 'Join the garrison', icon: 'user-shield' },
  recall: { name: 'Coming home', icon: 'home' },
};

/** What strength against strength means. A side twice as strong loses about one fight in ten. */
const oddsText = (ours: number, theirs: number) => {
  const ratio = ours / Math.max(theirs, 1);
  if (ratio >= 2.5) {
    return 'far weaker than your people';
  }
  if (ratio >= 1.6) {
    return 'weaker than your people';
  }
  if (ratio >= 0.9) {
    return 'a match for your people';
  }
  if (ratio >= 0.4) {
    return 'stronger than your people';
  }
  return 'far stronger than your people';
};

type Act = (action: string, payload?: object) => void;

const awayText = (mission: Away) => {
  switch (mission.state) {
    case 'gathering':
      return `gathering at the map edge for ${mission.site}`;
    case 'outbound':
      return `on the way to ${mission.site}, home in about ${plural(mission.minutes || 0, 'minute')}`;
    case 'there':
      return `at ${mission.site}, home in about ${plural(mission.minutes || 0, 'minute')}`;
  }
  return `on the way home from ${mission.site}, home in about ${plural(mission.minutes || 0, 'minute')}`;
};

/** The squads that are to go together. */
type Party = {
  ids: string[];
  going: number;
  might: number;
};

const SiteView = (props: {
  site: Site;
  party: Party;
  stay: number;
  act: Act;
}) => {
  const { site, party, stay, act } = props;
  const ready = party.ids.length > 0;
  return (
    <Line
      icon="map-marked-alt"
      name={
        <>
          {site.name}
          {!site.ours && (
            <Chip tone={site.hostile ? 'bad' : 'good'}>
              {site.hostile ? 'enemy' : 'at peace'}
            </Chip>
          )}
          {!!site.ours && <Chip tone="good">ours</Chip>}
          {!!site.quiet && <Chip tone="quiet">attacks nobody for now</Chip>}
        </>
      }
      text={
        <>
          {sentence(site.about)}, {plural(site.minutes, 'minute')} away.
          {!site.ours && ` About ${plural(site.guards, 'guard')}.`}
          {!site.ours &&
            party.going > 0 &&
            ` The watch is ${oddsText(party.might, site.watch)}. Those who come out to meet an attack are ${oddsText(party.might, site.first)}. The whole garrison, which has to fall to conquer or burn it, is ${oddsText(party.might, site.everybody)}.`}
          {!site.ours &&
            !site.hostile &&
            ' An attack means war, and so may a raid that is seen.'}
        </>
      }
    >
      {site.captives.length > 0 && (
        <Box>Held there: {site.captives.join(', ')}.</Box>
      )}
      {site.goods.length > 0 && (
        <Box>To be had there: {site.goods.join(', ')}.</Box>
      )}
      <Box className="Choices" mt={0.5}>
        {site.kinds.map((kind) => (
          <Button.Confirm
            key={kind.kind}
            icon={KINDS[kind.kind]?.icon}
            confirmContent="Send them?"
            disabled={!ready || !!kind.refusal}
            tooltip={kind.refusal || kind.about}
            onClick={() =>
              act('mission', {
                id: party.ids[0],
                others: party.ids.slice(1),
                site: site.name,
                kind: kind.kind,
                stay,
              })
            }
          >
            {KINDS[kind.kind]?.name || sentence(kind.kind)}
          </Button.Confirm>
        ))}
      </Box>
    </Line>
  );
};

/** A squad about to leave asks the players in it whether they come. */
const MarchAlong = (props: { mission: Away; act: Act }) => {
  const { mission, act } = props;
  const say = (going: boolean) =>
    act('march', { mission: mission.id, going: going ? 1 : 0 });
  return (
    <Box className="Choices" mt={0.5}>
      <Button
        icon="hiking"
        selected={mission.march === 'yes'}
        tooltip="Come to the map edge, where the squad gathers. You can be wounded, taken captive or killed, like everybody who goes."
        onClick={() => say(true)}
      >
        March along
      </Button>
      <Button
        icon="home"
        selected={mission.march === 'no'}
        onClick={() => say(false)}
      >
        Stay home
      </Button>
    </Box>
  );
};

const LEVIES: Record<string, string> = {
  goods: 'Goods',
  workers: 'Workers',
  nothing: 'Nothing',
};

const levyText = (holding: Holding) => {
  if (holding.sends === 'nothing') {
    return 'It sends nothing.';
  }
  const what =
    holding.sends === 'goods'
      ? `${plural(holding.goods, 'thing')} from its stores`
      : 'a worker or two';
  return `It sends ${what} every year, next in about ${plural(holding.levy_minutes, 'minute')}.`;
};

const HoldingView = (props: { holding: Holding; act: Act }) => {
  const { holding, act } = props;
  const commander = !!holding.levies.length;
  const { people, threat } = holding;
  return (
    <Line
      icon="flag"
      name={
        <>
          {holding.name}
          <Chip tone={holding.rises ? 'bad' : undefined}>
            the people are {holding.mood}
          </Chip>
          <Chip tone="quiet">
            {holding.change > 0
              ? 'and getting angrier'
              : holding.change < 0
                ? 'and calming down'
                : 'and stay so'}
          </Chip>
        </>
      }
      text={`${sentence(holding.about)}. ${levyText(holding)} ${plural(people.length, 'soldier')} hold${people.length === 1 ? 's' : ''} it, and it takes ${holding.need} to keep the people quiet.`}
      buttons={
        !!commander && (
          <Button.Confirm
            icon="door-open"
            confirmContent="Leave it to its old owners?"
            tooltip="Everybody there comes home."
            onClick={() => act('give_up', { site: holding.name })}
          >
            Give it up
          </Button.Confirm>
        )
      }
    >
      {!!threat && (
        <NoticeBox danger mt={0.5}>
          About {threat.count} of its old owners march on it. They are there in
          about {plural(threat.minutes, 'minute')}.
        </NoticeBox>
      )}
      {!!commander && (
        <Box className="Choices" mt={0.5}>
          {holding.levies.map((levy) => (
            <Button
              key={levy}
              selected={holding.sends === levy}
              onClick={() => act('levy', { site: holding.name, what: levy })}
            >
              {LEVIES[levy] || sentence(levy)}
            </Button>
          ))}
        </Box>
      )}
      {people.map((soldier, index) => (
        <Line
          key={soldier.key}
          icon={index === 0 ? 'crown' : 'user'}
          name={
            <>
              {soldier.name}
              {index === 0 && <Chip>administrator</Chip>}
              {!!soldier.wounded && <Chip tone="bad">wounded</Chip>}
            </>
          }
          buttons={
            !!commander &&
            people.length > 1 && (
              <Button
                icon="home"
                onClick={() =>
                  act('call_home', { site: holding.name, key: soldier.key })
                }
              >
                Call home
              </Button>
            )
          }
        />
      ))}
    </Line>
  );
};

const ReportView = (props: { title: string; lines: string[] }) => {
  const { title, lines } = props;
  const [open, setOpen] = useState(false);
  return (
    <Line
      icon="scroll"
      name={title}
      buttons={
        <Button
          icon={open ? 'chevron-up' : 'chevron-down'}
          onClick={() => setOpen(!open)}
        >
          {open ? 'Close' : 'Read'}
        </Button>
      }
    >
      {!!open &&
        lines.map((line, index) => (
          <Box key={`${index} ${line}`} mt={0.5}>
            {line}
          </Box>
        ))}
    </Line>
  );
};

/** The missions part of the Squads page: who is away, where to send whom, and what came of it. */
export const SquadMissions = (props: {
  data: MissionData;
  squads: MissionSquad[];
  act: (action: string, payload?: object) => void;
}) => {
  const { data, squads, act } = props;
  const {
    missions = [],
    mission_reports = [],
    mission_sites = [],
    holdings = [],
  } = data;
  const [chosen, setChosen] = useState<string[]>([]);
  const [stay, setStay] = useState(0);
  const free = squads.filter(
    (squad) => squad.mission && !squad.mission.on_mission,
  );
  const picked = free.filter((squad) => chosen.includes(squad.id));
  const sent = picked.length > 0 ? picked : free.slice(0, 1);
  const sum = (of: (mission: SquadMission) => number) =>
    sent.reduce(
      (total, squad) => total + (squad.mission ? of(squad.mission) : 0),
      0,
    );
  const going = sum((mission) => mission.going);
  const volunteers = sum((mission) => mission.volunteers || 0);
  const party = {
    ids: going + volunteers > 0 ? sent.map((squad) => squad.id) : [],
    going,
    might: sum((mission) => mission.blows) * sum((mission) => mission.lasts),
  };
  const toggle = (id: string) => {
    const now = sent.map((squad) => squad.id);
    setChosen(
      now.includes(id) ? now.filter((entry) => entry !== id) : [...now, id],
    );
  };
  return (
    <>
      {!!data.marching && (
        <NoticeBox info>
          You are away from the fortress.{' '}
          <Button icon="hiking" onClick={() => act('march_window')}>
            See the march
          </Button>
        </NoticeBox>
      )}
      {missions.length > 0 && (
        <Section title="Away on a mission">
          {missions.map((mission, index) => (
            <Line
              key={mission.id || `${index}`}
              icon={KINDS[mission.kind]?.icon || 'flag'}
              name={`${sentence(mission.squad)}: ${KINDS[mission.kind]?.name || sentence(mission.kind)}`}
              text={`${sentence(awayText(mission))}.${mission.names.length > 0 ? ` Away: ${mission.names.join(', ')}.` : ''}`}
            >
              {!!mission.march && <MarchAlong mission={mission} act={act} />}
            </Line>
          ))}
        </Section>
      )}
      {holdings.length > 0 && (
        <Section title="Sites the fortress holds">
          {holdings.map((holding) => (
            <HoldingView key={holding.name} holding={holding} act={act} />
          ))}
        </Section>
      )}
      {mission_sites.length > 0 && free.length > 0 && (
        <Section title="Send squads out">
          <Box className="Choices">
            {free.map((squad) => (
              <Button.Checkbox
                key={squad.id}
                checked={sent.includes(squad)}
                onClick={() => toggle(squad.id)}
              >
                {squad.name}
              </Button.Checkbox>
            ))}
          </Box>
          <Box mt={0.5} color="label">
            {going > 0
              ? `${going} can go. They may be hurt, taken or killed.`
              : "Nobody can be sent. Players' dwarves, the wounded and holders of a position stay home."}
            {volunteers > 0 &&
              ` ${plural(volunteers, 'player')} will be asked to march along.`}
          </Box>
          <Box className="Form" mt={0.5} mb={1}>
            <Box color="label">To stay at a site they take or join</Box>
            <NumberInput
              width="4rem"
              value={stay}
              minValue={0}
              maxValue={Math.max(going, 0)}
              step={1}
              onChange={setStay}
            />
            <Box className="Form__grow" color="label">
              {stay > 0 ? 'No players stay.' : 'At 0 half of them stay.'}
            </Box>
          </Box>
          {mission_sites.map((site) => (
            <SiteView
              key={site.name}
              site={site}
              party={party}
              stay={stay}
              act={act}
            />
          ))}
        </Section>
      )}
      {mission_reports.length > 0 && (
        <Section title="What the squads told">
          {mission_reports.map((report, index) => (
            <ReportView
              key={`${index} ${report.title}`}
              title={report.title}
              lines={report.lines}
            />
          ))}
        </Section>
      )}
    </>
  );
};
