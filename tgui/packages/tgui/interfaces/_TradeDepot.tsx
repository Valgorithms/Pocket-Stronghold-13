import {
  Box,
  Button,
  LabeledList,
  NoticeBox,
  NumberInput,
  Section,
  Stack,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type OurGood = {
  ref: string;
  name: string;
  value: string;
  offered: boolean;
};

type TheirGood = {
  id: string;
  name: string;
  have: number;
  wanted: number;
  value: string;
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
  mood?: 'bad' | 'average' | 'good';
};

const MOOD_TEXT = {
  bad: 'The merchants will not accept this.',
  average: 'The merchants think this is barely fair.',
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
          <Stack.Item grow>{good.name}</Stack.Item>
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

export const _TradeDepot = () => {
  const { act, data } = useBackend<Data>();
  const { caravan, status, appraisal, broker, can_trade, given, taken, mood } =
    data;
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
              </LabeledList>
              {caravan && !can_trade && (
                <NoticeBox mt={1}>Only the broker may trade.</NoticeBox>
              )}
            </Section>
          </Stack.Item>
          {caravan && (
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
