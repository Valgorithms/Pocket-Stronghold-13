import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  Section,
  Stack,
  Table,
  Tabs,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Labor = {
  id: string;
  label: string;
};

type Mode = {
  id: string;
  label: string;
};

type WorkDetail = {
  name: string;
  mode: string;
  labors: string[];
  members: string[];
};

type DwarfRow = {
  key: string;
  name: string;
  played: boolean;
  overrides: Record<string, string>;
  effective: Record<string, boolean>;
};

type Data = {
  can_manage: boolean;
  max_details: number;
  default_name: string;
  labors: Labor[];
  modes: Mode[];
  default_modes: Record<string, string>;
  details: WorkDetail[];
  dwarves: DwarfRow[];
};

const NEXT_OVERRIDE: Record<string, string> = {
  default: 'allow',
  allow: 'deny',
  deny: 'default',
};

const OVERRIDE_LABEL: Record<string, string> = {
  default: 'Auto',
  allow: 'On',
  deny: 'Off',
};

const MatrixTab = () => {
  const { act, data } = useBackend<Data>();
  const { can_manage, labors = [], dwarves = [] } = data;
  return (
    <Section title="Dwarf × Labor Matrix">
      {dwarves.length === 0 ? (
        <NoticeBox>No living dwarves in the fortress.</NoticeBox>
      ) : (
        <Table>
          <Table.Row header>
            <Table.Cell>Dwarf</Table.Cell>
            {labors.map((labor) => (
              <Table.Cell key={labor.id} textAlign="center">
                {labor.id}
              </Table.Cell>
            ))}
          </Table.Row>
          {dwarves.map((dwarf) => (
            <Table.Row key={dwarf.key}>
              <Table.Cell>
                {dwarf.name}
                {!!dwarf.played && (
                  <Box inline color="label" ml={0.5}>
                    (player)
                  </Box>
                )}
              </Table.Cell>
              {labors.map((labor) => {
                const override = dwarf.overrides[labor.id] || 'default';
                const allowed = !!dwarf.effective[labor.id];
                const color =
                  override === 'allow'
                    ? 'good'
                    : override === 'deny'
                      ? 'bad'
                      : allowed
                        ? undefined
                        : 'grey';
                return (
                  <Table.Cell key={labor.id} textAlign="center">
                    <Button
                      compact
                      color={color}
                      disabled={!can_manage}
                      tooltip={`Effective: ${allowed ? 'allowed' : 'blocked'} (override: ${override})`}
                      onClick={() =>
                        act('set_override', {
                          key: dwarf.key,
                          labor: labor.id,
                          value: NEXT_OVERRIDE[override] || 'default',
                        })
                      }
                    >
                      {OVERRIDE_LABEL[override] || 'Auto'}
                      {override === 'default' ? (allowed ? ' ✓' : ' ×') : ''}
                    </Button>
                  </Table.Cell>
                );
              })}
            </Table.Row>
          ))}
        </Table>
      )}
    </Section>
  );
};

const DetailsTab = () => {
  const { act, data } = useBackend<Data>();
  const {
    can_manage,
    max_details,
    default_name,
    labors = [],
    modes = [],
    default_modes = {},
    details = [],
    dwarves = [],
  } = data;
  const [name, setName] = useState('');
  const [mode, setMode] = useState('only');
  const [labor, setLabor] = useState(labors[0]?.id || 'mine');
  const modeOptions = modes.map((entry) => ({
    displayText: entry.label,
    value: entry.id,
  }));
  const laborOptions = labors.map((entry) => ({
    displayText: entry.label,
    value: entry.id,
  }));
  const modeLabel = (id: string) =>
    modes.find((entry) => entry.id === id)?.label || id;

  return (
    <>
      <Section title={`Default Rules (${default_name})`}>
        <Stack vertical>
          {labors.map((entry) => (
            <Stack.Item key={entry.id}>
              <Stack align="center">
                <Stack.Item grow>{entry.label}</Stack.Item>
                <Stack.Item>
                  <Dropdown
                    width="12rem"
                    disabled={!can_manage}
                    selected={modeLabel(default_modes[entry.id] || 'everyone')}
                    options={modeOptions}
                    onSelected={(value) =>
                      act('set_mode', {
                        name: default_name,
                        labor: entry.id,
                        mode: value,
                      })
                    }
                  />
                </Stack.Item>
              </Stack>
            </Stack.Item>
          ))}
        </Stack>
      </Section>

      {!!can_manage && (
        <Section title={`Create Detail (${details.length}/${max_details})`}>
          <Stack align="center">
            <Stack.Item grow>
              <Input
                fluid
                value={name}
                maxLength={32}
                placeholder="Detail name (e.g. Miners)"
                onChange={(value) => setName(value)}
              />
            </Stack.Item>
            <Stack.Item>
              <Dropdown
                width="10rem"
                selected={
                  labors.find((entry) => entry.id === labor)?.label || labor
                }
                options={laborOptions}
                onSelected={(value) => setLabor(value)}
              />
            </Stack.Item>
            <Stack.Item>
              <Dropdown
                width="11rem"
                selected={modeLabel(mode)}
                options={modeOptions}
                onSelected={(value) => setMode(value)}
              />
            </Stack.Item>
            <Stack.Item>
              <Button
                icon="plus"
                disabled={!name.trim() || details.length >= max_details}
                onClick={() => {
                  act('create', { name: name.trim(), labor, mode });
                  setName('');
                }}
              >
                Create
              </Button>
            </Stack.Item>
          </Stack>
        </Section>
      )}

      {details.length === 0 ? (
        <NoticeBox>No named work details configured.</NoticeBox>
      ) : (
        details.map((detail) => (
          <Section
            key={detail.name}
            title={detail.name}
            buttons={
              !!can_manage && (
                <Button.Confirm
                  icon="trash"
                  onClick={() => act('remove', { name: detail.name })}
                >
                  Remove
                </Button.Confirm>
              )
            }
          >
            <Stack align="center" mb={1}>
              <Stack.Item color="label">Mode:</Stack.Item>
              <Stack.Item>
                <Dropdown
                  width="12rem"
                  disabled={!can_manage}
                  selected={modeLabel(detail.mode)}
                  options={modeOptions}
                  onSelected={(value) =>
                    act('set_mode', { name: detail.name, mode: value })
                  }
                />
              </Stack.Item>
            </Stack>
            <Box mb={1}>
              <Box color="label" mb={0.5}>
                Labors:
              </Box>
              <Stack wrap>
                {labors.map((entry) => {
                  const active = detail.labors.includes(entry.id);
                  return (
                    <Stack.Item key={entry.id}>
                      <Button
                        compact
                        selected={active}
                        disabled={!can_manage}
                        onClick={() =>
                          act('toggle_labor', {
                            name: detail.name,
                            labor: entry.id,
                          })
                        }
                      >
                        {entry.id}
                      </Button>
                    </Stack.Item>
                  );
                })}
              </Stack>
            </Box>
            <Box>
              <Box color="label" mb={0.5}>
                Assigned dwarves ({detail.members.length}):
              </Box>
              <Stack wrap>
                {dwarves.map((dwarf) => {
                  const assigned = detail.members.includes(dwarf.key);
                  return (
                    <Stack.Item key={dwarf.key}>
                      <Button
                        compact
                        selected={assigned}
                        disabled={!can_manage}
                        onClick={() =>
                          act('assign_dwarf', {
                            name: detail.name,
                            key: dwarf.key,
                          })
                        }
                      >
                        {dwarf.name}
                      </Button>
                    </Stack.Item>
                  );
                })}
              </Stack>
            </Box>
          </Section>
        ))
      )}
    </>
  );
};

export const _WorkDetails = () => {
  const { data } = useBackend<Data>();
  const { can_manage } = data;
  const [tab, setTab] = useState<'matrix' | 'details'>('matrix');

  return (
    <Window theme="dwarf" width={680} height={600}>
      <Window.Content scrollable>
        {!can_manage && (
          <NoticeBox info>
            View only. Only the fortress leader or manager can edit work details.
          </NoticeBox>
        )}
        <Tabs>
          <Tabs.Tab
            selected={tab === 'matrix'}
            onClick={() => setTab('matrix')}
          >
            Labor Matrix
          </Tabs.Tab>
          <Tabs.Tab
            selected={tab === 'details'}
            onClick={() => setTab('details')}
          >
            Named Details
          </Tabs.Tab>
        </Tabs>
        {tab === 'matrix' ? <MatrixTab /> : <DetailsTab />}
      </Window.Content>
    </Window>
  );
};
