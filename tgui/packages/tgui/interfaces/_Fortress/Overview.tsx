import { Button, NoticeBox, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import {
  amount,
  Line,
  Meter,
  Nothing,
  Tile,
  Tiles,
} from '../common/dwarf/parts';
import { Entries } from './Chronicle';
import { ChronicleEntry, HubData } from './types';

type FirstStep = {
  id: string;
  title: string;
  tip: string;
  wiki: string;
  done: boolean;
};

type Data = HubData & {
  population: number;
  peak_population: number;
  created_wealth: number;
  exported_wealth: number;
  trade_enabled: boolean;
  artifacts: string[];
  next_title: {
    name: string;
    population: number;
    created_wealth: number;
    exported_wealth: number;
  } | null;
  election: { time_left: string } | null;
  civilian_alert_active: boolean;
  chronicle: ChronicleEntry[];
  first_steps?: { steps: FirstStep[]; done: number; total: number };
};

/** Where in the window each first step is done. */
const STEP_PAGE: Record<string, { page: string; words: string }> = {
  shelter: { page: 'plan', words: 'Mark out digging' },
  food: { page: 'stocks', words: 'See the stocks' },
  drink: { page: 'orders', words: 'Order some' },
  beds: { page: 'orders', words: 'Order beds' },
  workshop: { page: 'orders', words: 'Post an order' },
  defence: { page: 'squads', words: 'Raise a squad' },
};

const FirstSteps = () => {
  const { act, data } = useBackend<Data>();
  const { steps = [], done = 0, total = 0 } = data.first_steps || {};
  if (!steps.length || done >= total) {
    return null;
  }
  return (
    <Section title={`First steps: ${done} of ${total} done`}>
      {steps.map((step) => (
        <Line
          key={step.id}
          icon={step.done ? 'check-circle' : 'circle'}
          iconColor={step.done ? 'good' : undefined}
          name={step.title}
          text={step.done ? 'Done' : step.tip}
          buttons={
            !step.done && (
              <>
                {!!STEP_PAGE[step.id] && (
                  <Button
                    onClick={() =>
                      act('hub_page', { page: STEP_PAGE[step.id].page })
                    }
                  >
                    {STEP_PAGE[step.id].words}
                  </Button>
                )}
                <Button
                  icon="book-open"
                  onClick={() => act('open_wiki', { page: step.wiki })}
                >
                  Guide
                </Button>
              </>
            )
          }
        />
      ))}
    </Section>
  );
};

export const OverviewPage = () => {
  const { act, data } = useBackend<Data>();
  const { next_title, artifacts = [], chronicle = [] } = data;
  return (
    <>
      {!!data.civilian_alert_active && (
        <NoticeBox danger>
          The alert is sounding: civilians are on their way to the burrow.
        </NoticeBox>
      )}
      {!!data.election && (
        <NoticeBox info>
          The dwarves are electing a mayor. Vote on the Nobles page.
        </NoticeBox>
      )}
      <Tiles>
        <Tile
          value={amount(data.population)}
          label={
            data.peak_population > data.population
              ? `dwarves, once ${amount(data.peak_population)}`
              : 'living dwarves'
          }
        />
        <Tile value={amount(data.created_wealth)} label="wealth made here" />
        <Tile
          value={amount(data.exported_wealth)}
          label={data.trade_enabled ? 'wealth traded away' : 'no trade yet'}
        />
        <Tile value={amount(artifacts.length)} label="artifacts" />
      </Tiles>
      <FirstSteps />
      {next_title ? (
        <Section title={`To become a ${next_title.name.toLowerCase()}`}>
          <Meter
            label="Dwarves"
            value={data.population}
            goal={next_title.population}
          />
          <Meter
            label="Wealth made"
            value={data.created_wealth}
            goal={next_title.created_wealth}
          />
          {!!data.trade_enabled && (
            <Meter
              label="Wealth traded away"
              value={data.exported_wealth}
              goal={next_title.exported_wealth}
            />
          )}
        </Section>
      ) : (
        <Section title="Title">The fortress holds the highest title.</Section>
      )}
      <Section
        title="Lately"
        buttons={
          chronicle.length > 5 && (
            <Button onClick={() => act('hub_page', { page: 'chronicle' })}>
              The whole chronicle
            </Button>
          )
        }
      >
        <Entries entries={chronicle.slice(-5)} />
      </Section>
      <Section title="Artifacts">
        {artifacts.length === 0 && (
          <Nothing>
            No dwarf has made one yet. They come from strange moods.
          </Nothing>
        )}
        {artifacts.map((artifact, index) => (
          <Line key={index} icon="gem" name={artifact} />
        ))}
      </Section>
    </>
  );
};
