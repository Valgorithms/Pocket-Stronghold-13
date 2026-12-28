import { Button, Section } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Line, Nothing } from '../common/dwarf/parts';

type Petition = {
  id: number;
  kind: string;
  text: string;
  left: string;
};

type Data = {
  petitions: Petition[];
  promises: { kind: string; text: string; left: string }[];
  can_answer: boolean;
};

const KIND_ICON: Record<string, string> = {
  residency: 'music',
  shelter: 'home',
  tavern: 'beer',
  temple: 'place-of-worship',
  guildhall: 'graduation-cap',
};

export const PetitionsPage = () => {
  const { act, data } = useBackend<Data>();
  const { petitions = [], promises = [], can_answer } = data;
  const answer = (id: number, accept: number) =>
    act('answer_petition', { id, accept });
  return (
    <>
      <Section title="Waiting for an answer">
        {petitions.length === 0 && (
          <Nothing>Nobody asks anything of the fortress now.</Nothing>
        )}
        {petitions.length > 0 && !can_answer && (
          <Nothing>Whoever leads the fortress answers these.</Nothing>
        )}
        {petitions.map((petition) => (
          <Line
            key={petition.id}
            icon={KIND_ICON[petition.kind]}
            name={petition.text}
            text={`Waits ${petition.left} more.`}
            buttons={
              !!can_answer && (
                <>
                  <Button icon="check" onClick={() => answer(petition.id, 1)}>
                    Grant
                  </Button>
                  <Button icon="times" onClick={() => answer(petition.id, 0)}>
                    Refuse
                  </Button>
                </>
              )
            }
          />
        ))}
      </Section>
      {promises.length > 0 && (
        <Section title="Promised">
          {promises.map((promise) => (
            <Line
              key={promise.text}
              icon={KIND_ICON[promise.kind]}
              name={promise.text}
              text={`To be ready within ${promise.left}.`}
            />
          ))}
        </Section>
      )}
    </>
  );
};
