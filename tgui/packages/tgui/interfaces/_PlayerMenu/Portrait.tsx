import { Box, Button } from 'tgui-core/components';

import { useBackend } from '../../backend';

type Data = {
  picture: string | null;
};

/** The player's dwarf as they are now, and buttons to turn them round. */
export const Portrait = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Box className="Portrait">
      <Box className="Portrait__frame">
        {!!data.picture && (
          <img
            className="Portrait__picture"
            src={`data:image/png;base64,${data.picture}`}
            alt="Your dwarf"
          />
        )}
      </Box>
      <Box className="Portrait__turn">
        <Button
          icon="undo"
          tooltip="Turn left"
          onClick={() => act('turn', { right: false })}
        />
        <Button
          icon="redo"
          tooltip="Turn right"
          onClick={() => act('turn', { right: true })}
        />
      </Box>
    </Box>
  );
};
