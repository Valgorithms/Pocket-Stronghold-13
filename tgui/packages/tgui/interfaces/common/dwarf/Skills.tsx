import { Box, Button } from 'tgui-core/components';

/** What embark_skill_data() sends (dwarfs/code/modules/lobby/embark_prep_ui.dm). */
export type SkillData = {
  skills: { id: string; name: string }[];
  skill_levels: string[];
  skill_costs: number[];
};

/** "Mining (Proficient), Axe (Novice)", the best first. */
export const skillText = (data: SkillData, known: Record<string, number>) =>
  data.skills
    .filter((skill) => known[skill.id] > 1)
    .sort((a, b) => known[b.id] - known[a.id])
    .map((skill) => `${skill.name} (${data.skill_levels[known[skill.id] - 1]})`)
    .join(', ');

/** Every skill with its level, and buttons to pay for a higher one or give one back. */
export const Skills = (props: {
  data: SkillData;
  known: Record<string, number>;
  left: number;
  onLevel: (skill: string, level: number) => void;
}) => {
  const { data, known, left, onLevel } = props;
  const costs = data.skill_costs;
  return (
    <Box className="Skills">
      {data.skills.map((skill) => {
        const level = known[skill.id] || 1;
        const price = costs[level] - costs[level - 1];
        const highest = level >= costs.length;
        return (
          <Box
            key={skill.id}
            className={`Skills__row${level > 1 ? ' Skills__row--known' : ''}`}
          >
            <Box className="Skills__name">{skill.name}</Box>
            <Box className="Skills__level">{data.skill_levels[level - 1]}</Box>
            <Button
              icon="minus"
              disabled={level <= 1}
              tooltip={
                level > 1
                  ? `Get ${costs[level - 1] - costs[level - 2]} back`
                  : ''
              }
              onClick={() => onLevel(skill.id, level - 1)}
            />
            <Button
              icon="plus"
              disabled={highest || price > left}
              tooltip={highest ? 'As good as it starts' : `${price} points`}
              onClick={() => onLevel(skill.id, level + 1)}
            />
          </Box>
        );
      })}
    </Box>
  );
};
