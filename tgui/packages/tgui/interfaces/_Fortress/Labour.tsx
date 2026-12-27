import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Icon,
  Input,
  Section,
  Tooltip,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Chip, Nothing, sentence } from '../common/dwarf/parts';

type Named = {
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
  labors: Named[];
  modes: Named[];
  default_modes: Record<string, string>;
  details: WorkDetail[];
  dwarves: DwarfRow[];
};

/** The heads of the table's columns; a kind of work without one here goes by its own name. */
const SHORT: Record<string, string> = {
  workshop: 'Crafts',
  mine: 'Digging',
  farm: 'Farming',
  haul: 'Hauling',
  tidy: 'Tidying',
  socialise: 'Leisure',
};

const NEXT: Record<string, string> = {
  default: 'allow',
  allow: 'deny',
  deny: 'default',
};

const WHY: Record<string, string> = {
  default: 'By the rules below.',
  allow: 'Always, set by hand.',
  deny: 'Never, set by hand.',
};

const Cell = (props: { dwarf: DwarfRow; labor: Named }) => {
  const { act, data } = useBackend<Data>();
  const { dwarf, labor } = props;
  const set = dwarf.overrides[labor.id] || 'default';
  const does = !!dwarf.effective[labor.id];
  const classes = [
    'Labour__cell',
    does && 'Labour__cell--does',
    set !== 'default' && 'Labour__cell--set',
    !!data.can_manage && 'Labour__cell--live',
  ];
  return (
    <td>
      <Tooltip content={WHY[set]}>
        <Box
          className={classes.filter(Boolean).join(' ')}
          onClick={() =>
            data.can_manage &&
            act('set_override', {
              key: dwarf.key,
              labor: labor.id,
              value: NEXT[set],
            })
          }
        >
          <Icon name={does ? 'check' : 'times'} />
        </Box>
      </Tooltip>
    </td>
  );
};

const WhoDoesWhat = () => {
  const { data } = useBackend<Data>();
  const { can_manage, labors = [], dwarves = [] } = data;
  return (
    <Section title="Who does what">
      <table className="Labour">
        <thead>
          <tr>
            <th>Dwarf</th>
            {labors.map((labor) => (
              <th key={labor.id}>{SHORT[labor.id] || sentence(labor.id)}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {dwarves.map((dwarf) => (
            <tr key={dwarf.key}>
              <td>
                {dwarf.name}
                {!!dwarf.played && <Chip tone="quiet">player</Chip>}
              </td>
              {labors.map((labor) => (
                <Cell key={labor.id} dwarf={dwarf} labor={labor} />
              ))}
            </tr>
          ))}
        </tbody>
      </table>
      <Box color="label" mt={1}>
        {can_manage
          ? 'Click a square to say always, then never, then leave it to the rules. A bright edge marks what is set by hand.'
          : 'A bright edge marks what is set by hand. Only the leader and the manager change this.'}
      </Box>
    </Section>
  );
};

const useModes = () => {
  const { data } = useBackend<Data>();
  const { modes = [] } = data;
  return {
    options: modes.map((mode) => ({ displayText: mode.label, value: mode.id })),
    label: (id: string) => modes.find((mode) => mode.id === id)?.label || id,
  };
};

const Everybody = () => {
  const { act, data } = useBackend<Data>();
  const { can_manage, default_name, labors = [], default_modes = {} } = data;
  const modes = useModes();
  return (
    <Section title="The rule for each kind of work">
      {labors.map((labor) => (
        <Box key={labor.id} className="Form" mb={0.5}>
          <Box className="Form__grow">{labor.label}</Box>
          <Dropdown
            width="15rem"
            disabled={!can_manage}
            selected={modes.label(default_modes[labor.id] || 'everyone')}
            options={modes.options}
            onSelected={(mode) =>
              act('set_mode', { name: default_name, labor: labor.id, mode })
            }
          />
        </Box>
      ))}
    </Section>
  );
};

const Group = (props: { detail: WorkDetail }) => {
  const { act, data } = useBackend<Data>();
  const { can_manage, labors = [], dwarves = [] } = data;
  const { detail } = props;
  const modes = useModes();
  return (
    <Box className="Fold">
      <Box className="Form">
        <Box className="Form__grow" bold>
          {detail.name}
        </Box>
        <Dropdown
          width="15rem"
          disabled={!can_manage}
          selected={modes.label(detail.mode)}
          options={modes.options}
          onSelected={(mode) => act('set_mode', { name: detail.name, mode })}
        />
        {!!can_manage && (
          <Button.Confirm
            icon="trash"
            tooltip="Remove the group"
            confirmContent="Sure?"
            onClick={() => act('remove', { name: detail.name })}
          />
        )}
      </Box>
      <Box color="label" mt={1} mb={0.5}>
        Work
      </Box>
      <Box className="Choices">
        {labors.map((labor) => (
          <Button
            key={labor.id}
            selected={detail.labors.includes(labor.id)}
            disabled={!can_manage}
            onClick={() =>
              act('toggle_labor', { name: detail.name, labor: labor.id })
            }
          >
            {SHORT[labor.id] || sentence(labor.id)}
          </Button>
        ))}
      </Box>
      <Box color="label" mt={1} mb={0.5}>
        Dwarves
      </Box>
      <Box className="Choices">
        {dwarves.map((dwarf) => (
          <Button
            key={dwarf.key}
            selected={detail.members.includes(dwarf.key)}
            disabled={!can_manage}
            onClick={() =>
              act('assign_dwarf', { name: detail.name, key: dwarf.key })
            }
          >
            {dwarf.name}
          </Button>
        ))}
      </Box>
    </Box>
  );
};

const Groups = () => {
  const { act, data } = useBackend<Data>();
  const { can_manage, max_details, labors = [], details = [] } = data;
  const [name, setName] = useState('');
  const add = () => {
    if (name.trim()) {
      act('create', { name: name.trim(), labor: labors[0]?.id, mode: 'only' });
      setName('');
    }
  };
  return (
    <Section title="Groups">
      {!!can_manage && details.length < max_details && (
        <Box className="Form">
          <Box className="Form__grow">
            <Input
              fluid
              value={name}
              maxLength={32}
              placeholder="Miners"
              onChange={setName}
              onEnter={add}
            />
          </Box>
          <Button icon="plus" disabled={!name.trim()} onClick={add}>
            Make a group
          </Button>
        </Box>
      )}
      {details.length === 0 && (
        <Nothing>
          A group keeps some work for the dwarves in it, such as digging for
          miners.
        </Nothing>
      )}
      {details.map((detail) => (
        <Group key={detail.name} detail={detail} />
      ))}
    </Section>
  );
};

export const LabourPage = () => (
  <>
    <WhoDoesWhat />
    <Groups />
    <Everybody />
  </>
);
