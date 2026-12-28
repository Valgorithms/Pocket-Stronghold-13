import { useEffect, useRef } from 'react';
import { Box, Icon } from 'tgui-core/components';

/** "#a63" and "#AA6633" as "#aa6633". */
export const wholeColour = (colour: string) =>
  (colour.length === 4
    ? colour.replace(/[0-9a-f]/gi, (digit) => digit + digit)
    : colour
  ).toLowerCase();

/** How bright a colour looks, from 0 to 1. */
export const brightness = (colour: string) => {
  const parts = wholeColour(colour)
    .slice(1)
    .match(/../g)!
    .map((part) => parseInt(part, 16) / 255);
  return 0.3 * parts[0] + 0.59 * parts[1] + 0.11 * parts[2];
};

/** Any colour at all, from the computer's own picker. */
export const AnyColour = (props: {
  value: string;
  chosen?: boolean;
  onPick: (colour: string) => void;
}) => {
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);
  return (
    <label
      className={`Swatch Swatch--any${props.chosen ? ' Swatch--chosen' : ''}`}
      style={props.chosen ? { backgroundColor: props.value } : undefined}
      title="Another colour"
    >
      <Icon
        name="palette"
        color={
          props.chosen && brightness(props.value) > 0.5 ? '#1a120b' : undefined
        }
      />
      <input
        type="color"
        value={wholeColour(props.value)}
        // It reports every step of a drag: wait until the pointer rests.
        onChange={(event) => {
          const colour = event.target.value;
          clearTimeout(timer.current);
          timer.current = setTimeout(() => props.onPick(colour), 250);
        }}
      />
    </label>
  );
};

/** A row of colours to pick from, and any other colour where that is allowed. */
export const Colours = (props: {
  colours: { id: string; colour: string }[];
  chosen: string;
  onPick: (id: string) => void;
  onOther?: (colour: string) => void;
}) => {
  const { colours, chosen, onPick, onOther } = props;
  const same = (a: string, b: string) =>
    a === b ||
    (a.startsWith('#') &&
      b.startsWith('#') &&
      wholeColour(a) === wholeColour(b));
  return (
    <Box className="Swatches">
      {colours.map(({ id, colour }) => (
        <button
          key={id}
          type="button"
          className={`Swatch${same(id, chosen) ? ' Swatch--chosen' : ''}`}
          style={{ backgroundColor: colour }}
          title={id.startsWith('#') ? '' : id}
          onClick={() => onPick(id)}
        >
          {same(id, chosen) && (
            <Icon
              name="check"
              color={brightness(colour) > 0.5 ? '#1a120b' : '#fff4dc'}
            />
          )}
        </button>
      ))}
      {!!onOther && (
        <AnyColour
          value={chosen}
          chosen={!colours.some(({ id }) => same(id, chosen))}
          onPick={onOther}
        />
      )}
    </Box>
  );
};
