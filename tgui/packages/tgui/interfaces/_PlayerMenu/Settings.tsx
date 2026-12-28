import {
  Box,
  Button,
  Dropdown,
  NumberInput,
  Section,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { AnyColour } from './Colours';

/** One /datum/player_setting (dwarfs/code/modules/player_menu/player_settings.dm). */
type Setting = {
  id: string;
  name: string;
  hint: string | null;
  /** Why it can't be changed. */
  fixed: string | null;
} & (
  | { kind: 'switch'; value: boolean }
  | {
      kind: 'choice';
      value: string;
      options: { value: string; name: string }[];
    }
  | {
      kind: 'number';
      value: number;
      lowest: number;
      highest: number;
      unit: string;
    }
  | { kind: 'colour'; value: string }
);

type Data = {
  groups: { name: string; settings: Setting[] }[];
};

/** Options side by side as long as they fit in one line, else a list that opens. */
const FEW_OPTIONS = 5;

const Control = (props: { setting: Setting }) => {
  const { act } = useBackend<Data>();
  const { setting } = props;
  const set = (value: boolean | number | string) =>
    act('set', { setting: setting.id, value });
  switch (setting.kind) {
    case 'switch':
      return (
        <button
          type="button"
          className={`Switch${setting.value ? ' Switch--on' : ''}`}
          role="switch"
          aria-checked={!!setting.value}
          disabled={!!setting.fixed}
          onClick={() => set(!setting.value)}
        >
          <span className="Switch__knob" />
          <span className="Switch__text">{setting.value ? 'On' : 'Off'}</span>
        </button>
      );
    case 'choice': {
      const letters = setting.options.reduce(
        (sum, option) => sum + option.name.length,
        0,
      );
      if (setting.options.length > FEW_OPTIONS || letters > 60) {
        return (
          <Dropdown
            width="18rem"
            disabled={!!setting.fixed}
            selected={setting.value}
            displayText={
              setting.options.find((option) => option.value === setting.value)
                ?.name || setting.value
            }
            options={setting.options.map((option) => ({
              value: option.value,
              displayText: option.name,
            }))}
            onSelected={set}
          />
        );
      }
      return (
        <>
          {setting.options.map((option) => (
            <Button
              key={option.value}
              disabled={!!setting.fixed}
              selected={option.value === setting.value}
              onClick={() => set(option.value)}
            >
              {option.name}
            </Button>
          ))}
        </>
      );
    }
    case 'number':
      return (
        <>
          <NumberInput
            width="5rem"
            disabled={!!setting.fixed}
            minValue={setting.lowest}
            maxValue={setting.highest}
            step={1}
            value={setting.value}
            onChange={set}
          />
          <Box color="label">{setting.unit}</Box>
        </>
      );
    case 'colour':
      return <AnyColour chosen value={setting.value} onPick={set} />;
  }
};

/** A page that is a list of settings: Screen, Talk, Sound, After death and Admin. */
export const SettingsPage = () => {
  const { data } = useBackend<Data>();
  return (
    <>
      {(data.groups || []).map((group) => (
        <Section key={group.name} title={group.name}>
          {group.settings.map((setting) => (
            <Box key={setting.id} className="Line">
              <Box className="Line__main">
                <Box className="Line__name">{setting.name}</Box>
                {!!(setting.fixed || setting.hint) && (
                  <Box className="Line__text">
                    {setting.fixed || setting.hint}
                  </Box>
                )}
              </Box>
              <Box className="Line__buttons">
                <Control setting={setting} />
              </Box>
            </Box>
          ))}
        </Section>
      ))}
    </>
  );
};
