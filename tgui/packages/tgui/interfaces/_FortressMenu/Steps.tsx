import { Box } from 'tgui-core/components';

const STEPS = ['Pick a site', 'Pack the wagon', 'Set out'];

/** How far a new fortress has come, from its site to the way there. */
export const Steps = (props: { now: number }) => (
  <Box className="Steps">
    {STEPS.map((name, i) => (
      <span
        key={name}
        className={`Steps__step${i === props.now ? ' Steps__step--now' : ''}${
          i < props.now ? ' Steps__step--done' : ''
        }`}
      >
        <span className="Steps__number">{i + 1}</span>
        {name}
      </span>
    ))}
  </Box>
);
