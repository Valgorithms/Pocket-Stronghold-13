import {
  Box,
  Button,
  Dropdown,
  NumberInput,
  Section,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { Line, Meter, Nothing, sentence } from './common/dwarf/parts';

type Data = {
  playername: string;
  levels: string[];
  skills: {
    path: string;
    name: string;
    desc: string;
    level: number;
    exp: number;
    /** How far it is to the next level, and how far that is in all. */
    gained: number;
    step: number;
  }[];
  unknown: { path: string; name: string }[];
};

/** Admins: what somebody can do, and how well. */
export const _SkillPanel = () => {
  const { act, data } = useBackend<Data>();
  const { playername = '', levels = [], skills = [], unknown = [] } = data;
  return (
    <Window theme="dwarf" width={680} height={640}>
      <Window.Content scrollable>
        <Section title={playername || 'Nobody'}>
          {!skills.length && <Nothing>No skills yet.</Nothing>}
          {skills.map((skill) => (
            <Line
              key={skill.path}
              name={sentence(skill.name)}
              text={skill.desc}
              buttons={
                <>
                  <Dropdown
                    width="9rem"
                    options={levels}
                    selected={levels[skill.level - 1]}
                    onSelected={(level) =>
                      act('set_lvl', {
                        skill: skill.path,
                        number: levels.indexOf(level) + 1,
                      })
                    }
                  />
                  <NumberInput
                    width="4.5rem"
                    value={skill.exp}
                    minValue={0}
                    maxValue={100000}
                    step={1}
                    onChange={(number) =>
                      act('set_exp', { skill: skill.path, number })
                    }
                  />
                  <Button.Confirm
                    icon="trash"
                    tooltip="Take the skill away"
                    onClick={() => act('remove_skill', { skill: skill.path })}
                  />
                </>
              }
            >
              {skill.step > 0 && (
                <Meter
                  label="To the next level"
                  value={skill.gained}
                  goal={skill.step}
                />
              )}
            </Line>
          ))}
        </Section>
        {!!unknown.length && (
          <Section title="Teach">
            <Box className="Gestures Gestures--wide">
              {unknown.map((skill) => (
                <Button
                  key={skill.path}
                  icon="plus"
                  onClick={() => act('add_skill', { skill: skill.path })}
                >
                  {sentence(skill.name)}
                </Button>
              ))}
            </Box>
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
