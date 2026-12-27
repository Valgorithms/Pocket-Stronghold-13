import { useState } from 'react';
import {
  Box,
  Button,
  LabeledList,
  NoticeBox,
  NumberInput,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type OurGood = {
  ref: string;
  name: string;
  value: string;
  weight: number;
  offered: boolean;
  note: string | null;
  wanted: boolean;
};

type TheirGood = {
  id: string;
  name: string;
  have: number;
  wanted: number;
  value: string;
  weight: number;
  requested: number;
};

type DraftGood = {
  id: string;
  name: string;
  category: string;
  level: number;
};

const LEVELS = ['None', 'Some', 'Many', 'Lots'];

type Partner = {
  civ: string;
  race: string;
  nearest: string | null;
  distance: number;
  season: string;
  relations: number;
  status: string;
  can_message: boolean;
  tribute: boolean;
  strength: number;
  tribute_needed: number;
  can_demand: boolean;
  can_release: boolean;
};

type Data = {
  caravan: string | null;
  status: string;
  appraisal: string;
  broker: string | null;
  can_trade: boolean;
  leaves_in?: string;
  ours?: OurGood[];
  theirs?: TheirGood[];
  given?: string;
  taken?: string;
  mood?: 'bad' | 'average' | 'good' | null;
  home?: boolean;
  merchant_mood?: string;
  relations?: number;
  counter?: string[];
  load?: number;
  capacity?: number;
  wants?: string[];
  liaison?: boolean;
  signed?: boolean;
  can_agree?: boolean;
  news?: string[];
  draft?: DraftGood[];
  partners?: Partner[];
  race?: string;
};

const MOOD_TEXT = {
  bad: 'The merchants will not accept this.',
  average: 'The merchants would just about accept this.',
  good: 'The merchants are pleased with this deal.',
};

const OurGoods = () => {
  const { act, data } = useBackend<Data>();
  const { ours = [], can_trade } = data;
  return (
    <Section fill scrollable title="Fortress goods at the depot">
      {ours.length === 0 && (
        <Box color="label">
          Nothing to sell. Put goods on the depot or the tiles around it.
        </Box>
      )}
      {ours.map((good) => (
        <Stack key={good.ref} align="center" mb={0.5}>
          <Stack.Item grow>
            {good.name}
            {good.note && (
              <Box
                inline
                ml={1}
                color={good.note === 'stolen' ? 'bad' : 'label'}
              >
                ({good.note})
              </Box>
            )}
            {!!good.wanted && (
              <Box inline ml={1} color="good">
                (wanted)
              </Box>
            )}
          </Stack.Item>
          <Stack.Item color="label">{good.value}</Stack.Item>
          <Stack.Item>
            <Button.Checkbox
              checked={good.offered}
              disabled={!can_trade}
              onClick={() => act('offer', { ref: good.ref })}
            >
              Offer
            </Button.Checkbox>
          </Stack.Item>
        </Stack>
      ))}
    </Section>
  );
};

const TheirGoods = () => {
  const { act, data } = useBackend<Data>();
  const { theirs = [], can_trade } = data;
  return (
    <Section fill scrollable title="Caravan goods">
      {theirs.length === 0 && (
        <Box color="label">The caravan has nothing left.</Box>
      )}
      {theirs.map((good) => (
        <Stack key={good.id} align="center" mb={0.5}>
          <Stack.Item grow>
            {good.name}{' '}
            <Box inline color="label">
              x{good.have}
            </Box>
            {good.requested > 0 && (
              <Box inline ml={1} color="label">
                (asked for)
              </Box>
            )}
          </Stack.Item>
          <Stack.Item color="label">{good.value}</Stack.Item>
          <Stack.Item>
            <NumberInput
              width="45px"
              value={good.wanted}
              minValue={0}
              maxValue={good.have}
              step={1}
              disabled={!can_trade}
              onChange={(value) => act('want', { id: good.id, count: value })}
            />
          </Stack.Item>
        </Stack>
      ))}
    </Section>
  );
};

const Liaison = () => {
  const { act, data } = useBackend<Data>();
  const { news = [], draft = [], signed, can_agree } = data;
  const categories = Array.from(new Set(draft.map((good) => good.category)));
  return (
    <Section
      fill
      scrollable
      title="Trade agreement for next year"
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
      {news.map((line) => (
        <Box key={line} mb={0.5}>
          {line}
        </Box>
      ))}
      <Box color="label" my={1}>
        {signed
          ? "The agreement is signed. Next year's caravan brings what it asks for."
          : can_agree
            ? "Mark how much the fortress wants of each good. Next year's caravan brings it, and charges more the more you ask for."
            : "Only the fortress's leader can make the agreement."}
      </Box>
      {categories.map((category) => (
        <Section key={category} title={category}>
          {draft
            .filter((good) => good.category === category)
            .map((good) => (
              <Stack key={good.id} align="center" mb={0.5}>
                <Stack.Item grow>{good.name}</Stack.Item>
                <Stack.Item>
                  {LEVELS.map((label, level) => (
                    <Button
                      key={label}
                      selected={good.level === level}
                      disabled={!can_agree}
                      onClick={() => act('request', { id: good.id, level })}
                    >
                      {label}
                    </Button>
                  ))}
                </Stack.Item>
              </Stack>
            ))}
        </Section>
      ))}
    </Section>
  );
};

const Partners = () => {
  const { act, data } = useBackend<Data>();
  const { partners = [] } = data;
  return (
    <Section fill scrollable title="Other civilizations that may trade">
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
                Send messenger
              </Button>
              {partner.tribute ? (
                <Button
                  icon="handshake"
                  disabled={!partner.can_release}
                  tooltip="The fortress's leader can stop the tribute, which pleases them."
                  onClick={() => act('release_tribute', { civ: partner.civ })}
                >
                  Release from tribute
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
          <LabeledList>
            <LabeledList.Item label="People">
              {partner.race}, from {partner.nearest || 'afar'},{' '}
              {partner.distance} regions away
            </LabeledList.Item>
            <LabeledList.Item label="Comes in">
              {partner.season}
            </LabeledList.Item>
            <LabeledList.Item label="Relations">
              {partner.relations}/100
            </LabeledList.Item>
            <LabeledList.Item label="Status">{partner.status}</LabeledList.Item>
            <LabeledList.Item label="Tribute">
              {partner.tribute
                ? 'Pays tribute every year'
                : `None. They give in to a strength of ${partner.tribute_needed}; the fortress has ${partner.strength}`}
            </LabeledList.Item>
          </LabeledList>
        </Section>
      ))}
    </Section>
  );
};

export const _TradeDepot = () => {
  const { act, data } = useBackend<Data>();
  const { caravan, status, appraisal, broker, can_trade, given, taken, mood } =
    data;
  const [tab, setTab] = useState('trade');
  const partners = data.partners || [];
  const showLiaison = !!data.liaison && tab === 'liaison';
  const showPartners = partners.length > 0 && tab === 'partners';
  const showTrade = !!caravan && !showLiaison && !showPartners;
  return (
    <Window width={720} height={560}>
      <Window.Content>
        <Stack vertical fill>
          <Stack.Item>
            <Section
              title={caravan ? `Caravan from ${caravan}` : 'Trade depot'}
            >
              <LabeledList>
                <LabeledList.Item label="Caravan">{status}</LabeledList.Item>
                <LabeledList.Item label="Broker">
                  {broker || 'Nobody. Anyone may trade.'}
                </LabeledList.Item>
                <LabeledList.Item label="Your appraisal">
                  {appraisal}
                </LabeledList.Item>
                {!!data.wants?.length && (
                  <LabeledList.Item label="Home wants">
                    {data.wants.join(', ')} (paid well this year)
                  </LabeledList.Item>
                )}
                {caravan && (
                  <LabeledList.Item label="Merchants">
                    {data.merchant_mood} {data.race}; relations {data.relations}
                    /100
                  </LabeledList.Item>
                )}
                {caravan && (
                  <LabeledList.Item label="Wagon load">
                    <Box
                      inline
                      color={
                        (data.load || 0) > (data.capacity || 0)
                          ? 'bad'
                          : undefined
                      }
                    >
                      {data.load} of {data.capacity} after this deal
                    </Box>
                  </LabeledList.Item>
                )}
              </LabeledList>
              {caravan && !can_trade && (
                <NoticeBox mt={1}>Only the broker may trade.</NoticeBox>
              )}
            </Section>
          </Stack.Item>
          {(!!data.liaison || partners.length > 0) && (
            <Stack.Item>
              <Tabs>
                {!!caravan && (
                  <Tabs.Tab
                    selected={showTrade}
                    onClick={() => setTab('trade')}
                  >
                    Trade
                  </Tabs.Tab>
                )}
                {!!data.liaison && (
                  <Tabs.Tab
                    selected={showLiaison}
                    onClick={() => setTab('liaison')}
                  >
                    Liaison
                  </Tabs.Tab>
                )}
                {partners.length > 0 && (
                  <Tabs.Tab
                    selected={showPartners}
                    onClick={() => setTab('partners')}
                  >
                    Partners
                  </Tabs.Tab>
                )}
              </Tabs>
            </Stack.Item>
          )}
          {(showPartners || (!caravan && partners.length > 0)) && (
            <Stack.Item grow>
              <Partners />
            </Stack.Item>
          )}
          {showLiaison && (
            <Stack.Item grow>
              <Liaison />
            </Stack.Item>
          )}
          {showTrade && (
            <>
              <Stack.Item grow>
                <Stack fill>
                  <Stack.Item grow basis={0}>
                    <OurGoods />
                  </Stack.Item>
                  <Stack.Item grow basis={0}>
                    <TheirGoods />
                  </Stack.Item>
                </Stack>
              </Stack.Item>
              {!!data.counter?.length && (
                <Stack.Item>
                  <NoticeBox info>
                    <Stack align="center">
                      <Stack.Item grow>
                        The merchants would take this deal if you added{' '}
                        {data.counter.join(', ')}.
                      </Stack.Item>
                      <Stack.Item>
                        <Button
                          icon="check"
                          color="good"
                          disabled={!can_trade}
                          onClick={() => act('accept_counter')}
                        >
                          Accept
                        </Button>
                        <Button
                          icon="times"
                          disabled={!can_trade}
                          onClick={() => act('reject_counter')}
                        >
                          Reject
                        </Button>
                      </Stack.Item>
                    </Stack>
                  </NoticeBox>
                </Stack.Item>
              )}
              <Stack.Item>
                <Section>
                  <Stack align="center">
                    <Stack.Item grow>
                      <Box>
                        You give {given}, you take {taken}.
                      </Box>
                      {mood && (
                        <Box
                          bold
                          color={
                            mood === 'good'
                              ? 'good'
                              : mood === 'average'
                                ? 'average'
                                : 'bad'
                          }
                        >
                          {MOOD_TEXT[mood]}
                        </Box>
                      )}
                    </Stack.Item>
                    <Stack.Item>
                      <Button
                        icon="undo"
                        disabled={!can_trade}
                        onClick={() => act('clear')}
                      >
                        Clear
                      </Button>
                      <Button
                        icon="gift"
                        disabled={!can_trade}
                        tooltip="Give the offered goods away. Only the fortress's own goods can be gifts."
                        onClick={() => act('gift')}
                      >
                        Gift
                      </Button>
                      {!data.home && (
                        <Button.Confirm
                          icon="fist-raised"
                          color="bad"
                          disabled={!can_trade}
                          onClick={() => act('seize')}
                        >
                          Seize
                        </Button.Confirm>
                      )}
                      <Button
                        icon="handshake"
                        color="good"
                        disabled={!can_trade}
                        onClick={() => act('trade')}
                      >
                        Trade
                      </Button>
                    </Stack.Item>
                  </Stack>
                </Section>
              </Stack.Item>
            </>
          )}
        </Stack>
      </Window.Content>
    </Window>
  );
};
