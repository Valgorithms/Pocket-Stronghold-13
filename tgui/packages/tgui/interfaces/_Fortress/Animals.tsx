import { Button, Dropdown, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { amount, Chip, Line, Nothing, sentence } from '../common/dwarf/parts';
import { startPlanWith } from './Plan';
import { Counted, HubData } from './types';

type Animal = {
  ref: string;
  name: string;
  tame: boolean;
  near: boolean;
  pasture: string | null;
  follows: string | null;
  mine: boolean;
  where: string;
};

type Pasture = {
  name: string;
  holds: Counted[];
  where: string;
};

type Data = HubData & {
  near: Animal[];
  following: Animal[];
  pastures: Pasture[];
};

const ROAM = 'Let it roam';

const AnimalLine = (props: { animal: Animal }) => {
  const { act, data } = useBackend<Data>();
  const { pastures = [] } = data;
  const { animal } = props;
  const about = animal.follows
    ? `Follows ${animal.mine ? 'you' : animal.follows}`
    : animal.pasture
      ? `Kept in the ${animal.pasture} pasture`
      : 'Roams';
  return (
    <Line
      icon="paw"
      name={
        <>
          {sentence(animal.name)}
          {!!animal.tame && <Chip tone="good">tame</Chip>}
        </>
      }
      text={`${about}, ${animal.where === 'here' ? 'beside you' : animal.where}.`}
      buttons={
        <>
          {!!animal.mine && (
            <Button
              icon="hand-paper"
              onClick={() => act('animal_stay', { ref: animal.ref })}
            >
              Stay
            </Button>
          )}
          {!animal.mine && !!animal.tame && (
            <Button
              icon="shoe-prints"
              onClick={() => act('animal_follow', { ref: animal.ref })}
            >
              Follow me
            </Button>
          )}
          {!!animal.near && (pastures.length > 0 || !!animal.pasture) && (
            <Dropdown
              width="11rem"
              placeholder="Pasture..."
              selected=""
              options={[
                { displayText: ROAM, value: '' },
                ...pastures.map((pasture) => pasture.name),
              ]}
              onSelected={(pasture) =>
                act('animal_pasture', { ref: animal.ref, pasture })
              }
            />
          )}
        </>
      }
    />
  );
};

export const AnimalsPage = () => {
  const { act, data } = useBackend<Data>();
  const { hub, near = [], following = [], pastures = [] } = data;
  return (
    <>
      {following.length > 0 && (
        <Section title="Following you">
          {following.map((animal) => (
            <AnimalLine key={animal.ref} animal={animal} />
          ))}
        </Section>
      )}
      <Section
        title="Near you"
        buttons={
          near.length > 1 &&
          pastures.length > 0 && (
            <Dropdown
              width="13rem"
              placeholder="Drive them all to..."
              selected=""
              options={pastures.map((pasture) => pasture.name)}
              onSelected={(pasture) => act('pasture_all', { pasture })}
            />
          )
        }
      >
        {near.length === 0 && (
          <Nothing>
            Walk up to an animal to put it in a pasture or, if it is tame, have
            it follow you.
          </Nothing>
        )}
        {near.map((animal) => (
          <AnimalLine key={animal.ref} animal={animal} />
        ))}
      </Section>
      <Section
        title="Pastures"
        buttons={
          !!hub.can_manage && (
            <Button
              icon="map"
              onClick={() => {
                startPlanWith('zone', 'pasture');
                act('hub_page', { page: 'plan' });
              }}
            >
              Mark one out
            </Button>
          )
        }
      >
        {pastures.length === 0 && (
          <Nothing>The fortress has no pasture yet.</Nothing>
        )}
        {pastures.map((pasture) => (
          <Line
            key={pasture.name}
            icon="seedling"
            name={pasture.name}
            text={`${
              pasture.holds
                .map(
                  (entry) => `${sentence(entry.kind)} (${amount(entry.count)})`,
                )
                .join(', ') || 'No animals in it'
            }. ${sentence(pasture.where)}.`}
          />
        ))}
      </Section>
    </>
  );
};
