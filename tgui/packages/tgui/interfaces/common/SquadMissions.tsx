import { useState } from 'react';
import { Box, Button, Dropdown, Section } from 'tgui-core/components';

import { Chip, Line, plural, sentence } from './dwarf/parts';

/** What the commander's page knows of a squad's chances (missions.dm). */
export type SquadMission = {
  on_mission: boolean;
  going: number;
  watch_odds: Record<string, string>;
  garrison_odds: Record<string, string>;
};

type Away = {
  squad: string;
  site: string;
  kind: string;
  state: string;
  names: string[];
  minutes: number | null;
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
  hostile: boolean;
  quiet: boolean;
  kinds: Kind[];
  captives: string[];
  goods: string[];
};

export type MissionData = {
  missions?: Away[];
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
};

const awayText = (mission: Away) =>
  mission.state === 'gathering'
    ? `gathering at the map edge for ${mission.site}`
    : `${mission.state === 'outbound' ? 'on the way to' : 'on the way home from'} ${mission.site}, home in about ${plural(mission.minutes || 0, 'minute')}`;

const SiteView = (props: {
  site: Site;
  squad: MissionSquad;
  act: (action: string, payload?: object) => void;
}) => {
  const { site, squad, act } = props;
  const { mission } = squad;
  const ready = !!mission?.going && !mission.on_mission;
  return (
    <Line
      icon="map-marked-alt"
      name={
        <>
          {site.name}
          <Chip tone={site.hostile ? 'bad' : 'good'}>
            {site.hostile ? 'enemy' : 'at peace'}
          </Chip>
          {!!site.quiet && <Chip tone="quiet">attacks nobody for now</Chip>}
        </>
      }
      text={
        <>
          {sentence(site.about)}, {plural(site.minutes, 'minute')} away. About{' '}
          {plural(site.guards, 'guard')}.
          {!!ready &&
            ` The watch is ${mission.watch_odds[site.name]}. The garrison is ${mission.garrison_odds[site.name]}.`}
          {!site.hostile &&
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
                id: squad.id,
                site: site.name,
                kind: kind.kind,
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
  const { missions = [], mission_reports = [], mission_sites = [] } = data;
  const [chosen, setChosen] = useState('');
  const free = squads.filter(
    (squad) => squad.mission && !squad.mission.on_mission,
  );
  const squad = free.find((entry) => entry.id === chosen) || free[0];
  return (
    <>
      {missions.length > 0 && (
        <Section title="Away on a mission">
          {missions.map((mission) => (
            <Line
              key={`${mission.squad} ${mission.site}`}
              icon={KINDS[mission.kind]?.icon || 'flag'}
              name={`${mission.squad}: ${KINDS[mission.kind]?.name || sentence(mission.kind)}`}
              text={`${sentence(awayText(mission))}.${mission.names.length > 0 ? ` Away: ${mission.names.join(', ')}.` : ''}`}
            />
          ))}
        </Section>
      )}
      {mission_sites.length > 0 && !!squad && (
        <Section title="Send a squad out">
          <Box className="Form" mb={1}>
            <Dropdown
              width="16rem"
              selected={squad.name}
              options={free.map((entry) => ({
                displayText: entry.name,
                value: entry.id,
              }))}
              onSelected={setChosen}
            />
            <Box className="Form__grow" color="label">
              {squad.mission?.going
                ? `${squad.mission.going} can go. They may be hurt, taken or killed.`
                : "Nobody in it can go. Players' dwarves, the wounded and holders of a position stay home."}
            </Box>
          </Box>
          {mission_sites.map((site) => (
            <SiteView key={site.name} site={site} squad={squad} act={act} />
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
