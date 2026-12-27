import { useState } from 'react';
import {
  Box,
  Button,
  Collapsible,
  Dropdown,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';

/** What the commander's window knows of a squad's chances (missions.dm). */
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

const KIND_NAMES: Record<string, string> = {
  raid: 'Raid',
  attack: 'Attack',
  rescue: 'Free captives',
  recover: 'Recover treasure',
  tribute: 'Demand tribute',
};

const awayText = (mission: Away) =>
  mission.state === 'gathering'
    ? `gathering at the map edge for ${mission.site}`
    : `${mission.state === 'outbound' ? 'on the way to' : 'on the way home from'} ${mission.site}, home in about ${mission.minutes} minutes`;

const SiteView = (props: {
  site: Site;
  squad?: MissionSquad;
  act: (action: string, payload?: object) => void;
}) => {
  const { site, squad, act } = props;
  const ready = !!squad?.mission?.going && !squad.mission.on_mission;
  return (
    <Box mb={2}>
      <Box bold color={site.hostile ? 'bad' : 'good'}>
        {site.name}
      </Box>
      <Box>
        {site.about}, {site.minutes} minutes away.{' '}
        {site.hostile
          ? 'An enemy.'
          : 'At peace with the fortress. An attack means war, and so may a raid that is seen.'}
        {!!site.quiet && ' It attacks nobody for now.'}
      </Box>
      <Box>
        About {site.guards} guards.
        {ready &&
          ` The watch is ${squad.mission?.watch_odds[site.name]}. The garrison is ${squad.mission?.garrison_odds[site.name]}.`}
      </Box>
      {site.captives.length > 0 && (
        <Box>Held there: {site.captives.join(', ')}.</Box>
      )}
      {site.goods.length > 0 && (
        <Box>To be had there: {site.goods.join(', ')}.</Box>
      )}
      <Stack mt={0.5} wrap>
        {site.kinds.map((kind) => (
          <Stack.Item key={kind.kind}>
            <Button.Confirm
              disabled={!ready || !!kind.refusal}
              tooltip={kind.refusal || kind.about}
              onClick={() =>
                act('mission', {
                  id: squad?.id,
                  site: site.name,
                  kind: kind.kind,
                })
              }
            >
              {KIND_NAMES[kind.kind] || kind.kind}
            </Button.Confirm>
          </Stack.Item>
        ))}
      </Stack>
    </Box>
  );
};

/** The missions part of the Squads window: who is away, where to send whom, and what came of it. */
export const SquadMissions = (props: {
  data: MissionData;
  squads: MissionSquad[];
  act: (action: string, payload?: object) => void;
}) => {
  const { data, squads, act } = props;
  const { missions = [], mission_reports = [], mission_sites = [] } = data;
  const [chosen, setChosen] = useState('');
  const free = squads.filter((squad) => squad.mission && !squad.mission.on_mission);
  const squad = free.find((entry) => entry.id === chosen) || free[0];
  if (!missions.length && !mission_reports.length && !mission_sites.length) {
    return null;
  }
  return (
    <Section title="Missions">
      {missions.map((mission) => (
        <NoticeBox info key={`${mission.squad} ${mission.site}`}>
          {mission.squad}: {awayText(mission)}.
          {mission.names.length > 0 && ` Away: ${mission.names.join(', ')}.`}
        </NoticeBox>
      ))}
      {mission_sites.length > 0 && !!squad && (
        <>
          <Stack align="center" mb={1}>
            <Stack.Item>Send</Stack.Item>
            <Stack.Item>
              <Dropdown
                selected={squad.name}
                options={free.map((entry) => ({
                  displayText: entry.name,
                  value: entry.id,
                }))}
                onSelected={(value) => setChosen(value)}
              />
            </Stack.Item>
            <Stack.Item grow color="label">
              {squad.mission?.going
                ? `${squad.mission.going} can go. They may be hurt, taken or killed.`
                : "Nobody in it can go. Players' dwarves, the wounded and holders of a position stay home."}
            </Stack.Item>
          </Stack>
          {mission_sites.map((site) => (
            <SiteView key={site.name} site={site} squad={squad} act={act} />
          ))}
        </>
      )}
      {mission_reports.map((report, index) => (
        <Collapsible key={`${index} ${report.title}`} title={report.title}>
          {report.lines.map((line) => (
            <Box key={line}>{line}</Box>
          ))}
        </Collapsible>
      ))}
    </Section>
  );
};
