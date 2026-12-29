import { Box, Button, Icon, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Line, Nothing } from '../common/dwarf/parts';
import { FortressLine } from './FortressLine';
import { Account, FortressRow } from './types';

type Party = {
  leads: boolean;
  members: (Account & { leader: boolean; you: boolean })[];
  invited: Account[];
  limit: number;
};

type Data = {
  party: Party | null;
  invites: Account[];
  requests: (Account & { id: string; fortress: string })[];
  lobby: (Account & { taken: boolean })[];
  fortresses: FortressRow[];
  found_refusal: string | null;
};

const Way = (props: {
  icon: string;
  name: string;
  text: string;
  page?: string;
  action?: string;
  refusal?: string | null;
}) => {
  const { act } = useBackend();
  return (
    <button
      type="button"
      className={`Way${props.action ? ' Way--first' : ''}`}
      disabled={!!props.refusal}
      onClick={() =>
        props.action ? act(props.action) : act('hub_page', { page: props.page })
      }
    >
      <Icon className="Way__icon" name={props.icon} />
      <span className="Way__name">{props.name}</span>
      <span className="Way__text">{props.refusal || props.text}</span>
    </button>
  );
};

/** What somebody else waits for this player to answer. */
const Answers = () => {
  const { act, data } = useBackend<Data>();
  if (!data.invites.length && !data.requests.length) {
    return null;
  }
  return (
    <Section title="Waiting for your answer">
      {data.invites.map(({ key, name }) => (
        <Line
          key={key}
          icon="user-plus"
          name={`${name} invites you to their party`}
          buttons={
            <>
              <Button
                icon="check"
                color="good"
                onClick={() => act('party_answer', { key, accept: true })}
              >
                Join
              </Button>
              <Button
                icon="times"
                onClick={() => act('party_answer', { key, accept: false })}
              >
                Decline
              </Button>
            </>
          }
        />
      ))}
      {data.requests.map(({ id, key, name, fortress }) => (
        <Line
          key={`${id} ${key}`}
          icon="hand-paper"
          name={`${name} asks to join ${fortress}`}
          buttons={
            <>
              <Button
                icon="check"
                color="good"
                onClick={() => act('request_answer', { id, key, accept: true })}
              >
                Let in
              </Button>
              <Button
                icon="times"
                onClick={() =>
                  act('request_answer', { id, key, accept: false })
                }
              >
                Turn away
              </Button>
            </>
          }
        />
      ))}
    </Section>
  );
};

const PartySection = () => {
  const { act, data } = useBackend<Data>();
  const { party, lobby } = data;
  const leads = !party || party.leads;
  const full = !!party && party.members.length >= party.limit;
  return (
    <Section
      title="Your party"
      buttons={
        !!party && (
          <Button icon="sign-out-alt" onClick={() => act('party_leave')}>
            {party.members.length > 1 ? 'Leave' : 'Break up'}
          </Button>
        )
      }
    >
      {party ? (
        party.members.map(({ key, name, leader, you }) => (
          <Line
            key={key}
            icon={leader ? 'crown' : 'user'}
            name={
              <>
                {name}
                {!!you && <Chip tone="quiet">you</Chip>}
                {!!leader && <Chip>leads</Chip>}
              </>
            }
            buttons={
              !!party.leads &&
              !you && (
                <>
                  <Button
                    icon="crown"
                    onClick={() => act('party_lead', { key })}
                  >
                    Let them lead
                  </Button>
                  <Button.Confirm
                    icon="user-minus"
                    tooltip="Take them out of the party"
                    onClick={() => act('party_remove', { key })}
                  />
                </>
              )
            }
          />
        ))
      ) : (
        <Nothing>
          Set out together: everybody in your party becomes one of the seven
          dwarves of the wagon, or walks the same adventure.
        </Nothing>
      )}
      {party?.invited.map(({ key, name }) => (
        <Line
          key={key}
          icon="envelope"
          name={
            <>
              {name}
              <Chip tone="quiet">invited</Chip>
            </>
          }
          buttons={
            !!party.leads && (
              <Button
                icon="times"
                onClick={() => act('party_uninvite', { key })}
              >
                Take back
              </Button>
            )
          }
        />
      ))}
      {!!leads && !full && (
        <Box className="Fold">
          {lobby.length === 0 ? (
            <Box color="label">
              Nobody else is in the lobby. Players show up here as they arrive.
            </Box>
          ) : (
            <Box className="Choices">
              {lobby.map(({ key, name, taken }) => (
                <Button
                  key={key}
                  icon="user-plus"
                  disabled={taken}
                  tooltip={taken ? 'Already in a party' : 'Invite'}
                  onClick={() => act('party_invite', { key })}
                >
                  {name}
                </Button>
              ))}
            </Box>
          )}
        </Box>
      )}
    </Section>
  );
};

export const StartPage = () => {
  const { data } = useBackend<Data>();
  return (
    <>
      <Answers />
      {!data.found_refusal && (
        <Way
          icon="play"
          name="Start a fortress now"
          text="We pick the best free place, by a river and woods where we can, and pack the wagon. You arrive as one of seven dwarves. The other six work on their own."
          action="quick_start"
        />
      )}
      <Box className="Ways">
        <Way
          icon="mountain"
          name="Plan a fortress"
          text="Choose the place, the dwarves and the supplies yourself."
          page="world"
          refusal={data.found_refusal}
        />
        <Way
          icon="door-open"
          name="Join a fortress"
          text="Take a dwarf in one that somebody else has founded."
          page="fortresses"
        />
        <Way
          icon="hiking"
          name="Go on an adventure"
          text="Walk the world alone or with your party."
          page="adventure"
        />
      </Box>
      <Section title="Your fortresses">
        {data.fortresses.length === 0 && (
          <Nothing>
            You belong to no fortress yet. The ones you found, join or are
            invited to show up here.
          </Nothing>
        )}
        {data.fortresses.map((row) => (
          <FortressLine key={row.id} row={row} />
        ))}
      </Section>
      <PartySection />
    </>
  );
};
