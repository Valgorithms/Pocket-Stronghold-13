import { Box } from 'tgui-core/components';

/** How hot the metal is. Its steps are the ones that make the spots narrower (spot_width() in forging.dm). */
export const Heat = (props: { heat: number; hottest: number }) => {
  const { heat, hottest } = props;
  return (
    <Box className="Heat">
      <Box className="Heat__text">
        <span>Heat</span>
        <span>
          {heat <= 0
            ? 'Cold'
            : heat < 100
              ? 'Nearly cold'
              : heat < 200
                ? 'Cooling'
                : 'Red-hot'}
        </span>
      </Box>
      <Box className="Heat__bar">
        <Box
          className="Heat__fill"
          style={{ width: `${Math.min(heat / hottest, 1) * 100}%` }}
        />
      </Box>
    </Box>
  );
};
