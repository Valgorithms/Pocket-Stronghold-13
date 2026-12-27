import { useState } from 'react';
import {
  Box,
  Button,
  NoticeBox,
  NumberInput,
  Section,
  Tabs,
} from 'tgui-core/components';
import { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Good, Goods } from './common/dwarf/Goods';
import {
  Chip,
  Line,
  Meter,
  Nothing,
  plural,
  sentence,
} from './common/dwarf/parts';

type OurGood = {
  id: string;
  name: string;
  /** How many lie in one stack. */
  pieces: number;
  value: string;
  weight: number;
  have: number;
  offered: number;
  note: string | null;
  wanted: BooleanLike;
  picture: string;
};

type TheirGood = {
  id: string;
  name: string;
  /** What a tool's head is made of. */
  metal: string | null;
  have: number;
  wanted: number;
  value: string;
  weight: number;
  requested: number;
  picture: string;
};

type DraftGood = {
  id: string;
  name: string;
  category: string;
  level: number;
};

type Partner = {
  civ: string;
  race: string;
  nearest: string | null;
  distance: number;
  season: string;
  relations: number;
  status: string;
  can_message: BooleanLike;
  tribute: BooleanLike;
  strength: number;
  tribute_needed: number;
  can_demand: BooleanLike;
  can_release: BooleanLike;
};

type Data = {
  /** By the names the goods give in "picture". */
  pictures?: Record<string, string>;
  caravan: string | null;
  status: string;
  appraisal: string;
  broker: string | null;
  can_trade: BooleanLike;
  leaves_in?: string;
  ours?: OurGood[];
  theirs?: TheirGood[];
  given?: string;
  taken?: string;
  mood?: 'bad' | 'average' | 'good' | null;
  home?: BooleanLike;
  merchant_mood?: string;
  relations?: number;
  /** What they want added to the deal, in words. */
  counter?: string | null;
  load?: number;
  capacity?: number;
  wants?: string[];
  liaison?: BooleanLike;
  signed?: BooleanLike;
  can_agree?: BooleanLike;
  news?: string[];
  draft?: DraftGood[];
  partners?: Partner[];
  race?: string;
};

const LEVELS = ['None', 'Some', 'Many', 'Lots'];

const MOODS = {
  bad: 'The merchants won’t accept this.',
  average: 'The merchants would just about accept this.',
  good: 'The merchants are pleased with this deal.',
};

const HowMany = (props: {
  count: number;
  most: number;
  word: string;
  onChange: (count: number) => void;
}) => {
  const { count, most, word, onChange } = props;
  const { can_trade } = useBackend<Data>().data;
  if (most === 1) {
    return (
      <Button
        selected={count > 0}
        icon={count > 0 ? 'check' : undefined}
        disabled={!can_trade}
        onClick={() => onChange(count ? 0 : 1)}
      >
        {word}
      </Button>
    );
  }
  return (
    <>
      <NumberInput
        width="3.4rem"
        value={count}
        minValue={0}
        maxValue={most}
        step={1}
        disabled={!can_trade}
        onChange={onChange}
      />
      <Button
        selected={count === most}
        disabled={!can_trade}
        onClick={() => onChange(count === most ? 0 : most)}
      >
        All {most}
      </Button>
    </>
  );
};

const Deal = () => {
  const { act, data } = useBackend<Data>();
  const { can_trade, mood, given, taken, load = 0, capacity = 0 } = data;
  return (
    <Box className="Deal">
      <Box className="Deal__sides">
        <Box className="Deal__side">
          <Box className="Deal__value">{given}</Box>
          <Box className="Deal__label">you give</Box>
        </Box>
        <Box className="Deal__side">
          <Box className="Deal__value">{taken}</Box>
          <Box className="Deal__label">you take</Box>
        </Box>
      </Box>
      <Box className="Deal__middle">
        <Box className={`Deal__mood Deal__mood--${mood || 'none'}`}>
          {mood ? MOODS[mood] : 'Pick goods on both sides.'}
        </Box>
        <Meter label="On their wagons" value={load} goal={capacity} />
      </Box>
      <Box className="Deal__buttons">
        <Button
          className="Button--big"
          icon="handshake"
          color="good"
          disabled={!can_trade || !mood}
          onClick={() => act('trade')}
        >
          Trade
        </Button>
        <Box>
          <Button
            icon="undo"
            disabled={!can_trade}
            onClick={() => act('clear')}
          >
            Clear
          </Button>
          <Button.Confirm
            icon="gift"
            disabled={!can_trade}
            tooltip="Give away what you offer. Only the fortress's own goods can be gifts."
            onClick={() => act('gift')}
          >
            Give it away
          </Button.Confirm>
          {!data.home && (
            <Button.Confirm
              icon="fist-raised"
              color="bad"
              disabled={!can_trade}
              tooltip="Take the goods you picked without paying. The merchants won't forget it."
              onClick={() => act('seize')}
            >
              Seize
            </Button.Confirm>
          )}
        </Box>
      </Box>
    </Box>
  );
};

const Trade = () => {
  const { act, data } = useBackend<Data>();
  const { ours = [], theirs = [], pictures = {}, counter } = data;
  return (
    <Box className="Depot__trade">
      {!data.can_trade && (
        <NoticeBox>
          Only the broker{data.broker ? `, ${data.broker},` : ''} may trade.
        </NoticeBox>
      )}
      {!!data.wants?.length && (
        <Box className="Depot__wants">
          They pay well for
          {data.wants.map((want) => (
            <Chip key={want} tone="good">
              {want}
            </Chip>
          ))}
        </Box>
      )}
      <Box className="Depot__sides">
        <Goods
          title="Our goods"
          goods={ours}
          empty="Nothing to sell. Put goods on the depot or the tiles around it."
        >
          {(good) => (
            <Good
              key={good.id}
              picture={pictures[good.picture]}
              name={
                good.pieces > 1 ? `${good.name} (${good.pieces})` : good.name
              }
              chosen={good.offered > 0}
              notes={
                <>
                  {!!good.wanted && <Chip tone="good">wanted</Chip>}
                  {!!good.note && (
                    <Chip tone={good.note === 'stolen' ? 'bad' : 'quiet'}>
                      {good.note}
                    </Chip>
                  )}
                </>
              }
              text={`Worth ${good.value}${good.have > 1 ? ' each' : ''}`}
              buttons={
                <HowMany
                  count={good.offered}
                  most={good.have}
                  word="Offer"
                  onChange={(count) =>
                    act('offer_goods', { id: good.id, count })
                  }
                />
              }
            />
          )}
        </Goods>
        <Goods
          title="Their goods"
          goods={theirs}
          empty="The caravan has nothing left."
        >
          {(good) => (
            <Good
              key={good.id}
              picture={pictures[good.picture]}
              name={good.name}
              chosen={good.wanted > 0}
              notes={
                <>
                  {!!good.metal && <Chip tone="quiet">{good.metal}</Chip>}
                  {good.requested > 0 && (
                    <Chip tone="quiet">you asked for it</Chip>
                  )}
                </>
              }
              text={`Costs ${good.value}${good.have > 1 ? ' each' : ''}`}
              buttons={
                <HowMany
                  count={good.wanted}
                  most={good.have}
                  word="Take"
                  onChange={(count) => act('want', { id: good.id, count })}
                />
              }
            />
          )}
        </Goods>
      </Box>
      {!!counter && (
        <NoticeBox info>
          <Box className="Notice">
            <Box className="Notice__text">
              They would take this deal if you added {counter}.
            </Box>
            <Button
              icon="check"
              color="good"
              disabled={!data.can_trade}
              onClick={() => act('accept_counter')}
            >
              Add it and trade
            </Button>
            <Button
              icon="times"
              disabled={!data.can_trade}
              onClick={() => act('reject_counter')}
            >
              No
            </Button>
          </Box>
        </NoticeBox>
      )}
      <Deal />
    </Box>
  );
};

const Agreement = () => {
  const { act, data } = useBackend<Data>();
  const { news = [], draft = [], signed, can_agree } = data;
  const categories = Array.from(new Set(draft.map((good) => good.category)));
  return (
    <Box className="Depot__page">
      {news.length > 0 && (
        <Section title="News from home">
          {news.map((line) => (
            <Line key={line} name={line} />
          ))}
        </Section>
      )}
      <Section
        title="What next year’s caravan brings"
        buttons={
          <Button
            icon="file-signature"
            color="good"
            disabled={!can_agree}
            onClick={() => act('sign')}
          >
            {signed ? 'Signed' : 'Sign'}
          </Button>
        }
      >
        <Box className="Depot__hint">
          {signed
            ? 'The agreement is signed.'
            : can_agree
              ? 'Mark how much the fortress wants of each good. The more you ask for, the more they charge.'
              : 'Only the fortress’s leader can make the agreement.'}
        </Box>
        <Box className="Halves Halves--wide">
          {categories.map((category) => (
            <Section key={category} title={category}>
              {draft
                .filter((good) => good.category === category)
                .map((good) => (
                  <Line
                    key={good.id}
                    name={good.name}
                    buttons={LEVELS.map((label, level) => (
                      <Button
                        key={label}
                        selected={good.level === level}
                        disabled={!can_agree}
                        onClick={() => act('request', { id: good.id, level })}
                      >
                        {label}
                      </Button>
                    ))}
                  />
                ))}
            </Section>
          ))}
        </Box>
      </Section>
    </Box>
  );
};

const Peoples = () => {
  const { act, data } = useBackend<Data>();
  const { partners = [] } = data;
  return (
    <Box className="Depot__page">
      {!partners.length && <Nothing>Nobody else trades out here.</Nothing>}
      {partners.map((partner) => (
        <Section
          key={partner.civ}
          title={partner.civ}
          buttons={
            <>
              <Button
                icon="envelope"
                disabled={!partner.can_message}
                tooltip="The fortress's leader can send a messenger once a year to ask for a caravan."
                onClick={() => act('messenger', { civ: partner.civ })}
              >
                Ask for a caravan
              </Button>
              {partner.tribute ? (
                <Button
                  icon="handshake"
                  disabled={!partner.can_release}
                  tooltip="The fortress's leader can stop the tribute, which pleases them."
                  onClick={() => act('release_tribute', { civ: partner.civ })}
                >
                  End the tribute
                </Button>
              ) : (
                <Button.Confirm
                  icon="crown"
                  disabled={!partner.can_demand}
                  tooltip="The fortress's leader can demand tribute once a year. They give in only if the fortress is strong enough, and a refusal angers them."
                  onClick={() => act('tribute', { civ: partner.civ })}
                >
                  Demand tribute
                </Button.Confirm>
              )}
            </>
          }
        >
          <Line
            icon="map-marker-alt"
            name={`${sentence(partner.race)} from ${partner.nearest || 'afar'}`}
            text={`${plural(partner.distance, 'region')} away. Their caravans come in ${partner.season}.`}
          />
          <Line icon="handshake" name={sentence(partner.status)} />
          <Line
            icon="crown"
            name={
              partner.tribute
                ? 'They pay tribute every year'
                : 'They pay no tribute'
            }
            text={
              partner.tribute
                ? undefined
                : `They give in to a strength of ${partner.tribute_needed}. The fortress has ${partner.strength}.`
            }
          />
          <Meter
            label="How much they like us"
            value={partner.relations}
            goal={100}
          />
        </Section>
      ))}
    </Box>
  );
};

export const _TradeDepot = () => {
  const { data } = useBackend<Data>();
  const { caravan, status, partners = [] } = data;
  const [opened, setOpened] = useState('trade');
  const pages: [string, string, () => React.JSX.Element][] = [];
  if (caravan) {
    pages.push(['trade', 'Trade', Trade]);
  }
  if (data.liaison) {
    pages.push(['agreement', 'Next year', Agreement]);
  }
  if (partners.length) {
    pages.push(['peoples', 'Other peoples', Peoples]);
  }
  const [page, , Page] = pages.find(([id]) => id === opened) ||
    pages[0] || ['none', '', null];
  return (
    <Window theme="dwarf" width={860} height={640}>
      <Window.Content>
        <Box className="Depot">
          <Box className="Depot__head">
            <Box className="Depot__name">
              {caravan ? `Caravan from ${caravan}` : 'No caravan is here'}
            </Box>
            <Box className="Depot__chips">
              {!!caravan && (
                <>
                  <Chip>leaves in {data.leaves_in}</Chip>
                  <Chip
                    tone={
                      data.merchant_mood === 'angry' ||
                      data.merchant_mood === 'annoyed'
                        ? 'bad'
                        : 'good'
                    }
                  >
                    {data.merchant_mood} {data.race}
                  </Chip>
                  <Chip>they like us {data.relations} of 100</Chip>
                </>
              )}
              <Chip>
                {data.broker ? `broker: ${data.broker}` : 'anyone may trade'}
              </Chip>
              <Chip>
                your eye for prices: {(data.appraisal || '').toLowerCase()}
              </Chip>
            </Box>
            {!caravan && <Box className="Depot__hint">{status}</Box>}
          </Box>
          {pages.length > 1 && (
            <Tabs>
              {pages.map(([id, name]) => (
                <Tabs.Tab
                  key={id}
                  selected={id === page}
                  onClick={() => setOpened(id)}
                >
                  {name}
                </Tabs.Tab>
              ))}
            </Tabs>
          )}
          {!!Page && <Page />}
        </Box>
      </Window.Content>
    </Window>
  );
};
