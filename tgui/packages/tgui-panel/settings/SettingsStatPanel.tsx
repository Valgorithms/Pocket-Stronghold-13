import { useDispatch, useSelector } from 'tgui/backend';
import {
  Box,
  Button,
  LabeledList,
  Section,
  Slider,
  Stack,
} from 'tgui-core/components';
import { toFixed } from 'tgui-core/math';

import { updateSettings } from './actions';
import { selectSettings } from './selectors';

const TabsViews = [
  { style: 'default', name: 'Tabs' },
  { style: 'classic', name: 'Buttons' },
  { style: 'scrollable', name: 'One line' },
];

export function SettingsStatPanel(props) {
  const { statLinked, statFontSize, statTabsStyle } =
    useSelector(selectSettings);
  const dispatch = useDispatch();

  return (
    <Section fill>
      <Stack fill vertical>
        <Stack.Item>
          <LabeledList>
            <LabeledList.Item label="Tabs" verticalAlign="middle">
              {TabsViews.map(({ style, name }) => (
                <Button
                  key={style}
                  color="transparent"
                  selected={statTabsStyle === style}
                  onClick={() =>
                    dispatch(updateSettings({ statTabsStyle: style }))
                  }
                >
                  {name}
                </Button>
              ))}
            </LabeledList.Item>
            <LabeledList.Item label="Font size">
              <Stack.Item grow>
                {statLinked ? (
                  <Box color="label">The same as in the chat.</Box>
                ) : (
                  <Slider
                    width="100%"
                    step={1}
                    stepPixelSize={20}
                    minValue={8}
                    maxValue={32}
                    value={statFontSize}
                    unit="px"
                    format={(value) => toFixed(value)}
                    onChange={(e, value) =>
                      dispatch(updateSettings({ statFontSize: value }))
                    }
                  />
                )}
              </Stack.Item>
            </LabeledList.Item>
          </LabeledList>
        </Stack.Item>
        <Stack.Divider mt={2.5} />
        <Stack.Item textAlign="center">
          <Button
            fluid
            icon={statLinked ? 'unlink' : 'link'}
            onClick={() =>
              dispatch(updateSettings({ statLinked: !statLinked }))
            }
          >
            {statLinked ? 'Give it its own font size' : 'Use the font size of the chat'}
          </Button>
        </Stack.Item>
      </Stack>
    </Section>
  );
}
