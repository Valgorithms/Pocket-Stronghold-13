import { ReactNode } from 'react';
import { Box, Icon } from 'tgui-core/components';

/** A number that matters, with what it counts under it. */
export const Tile = (props: { value: ReactNode; label: string }) => (
  <Box className="Tile">
    <Box className="Tile__value">{props.value}</Box>
    <Box className="Tile__label">{props.label}</Box>
  </Box>
);

export const Tiles = (props: { children: ReactNode }) => (
  <Box className="Tiles">{props.children}</Box>
);

/** How far something is on its way to a goal. */
export const Meter = (props: {
  label: string;
  value: number;
  goal: number;
}) => {
  const { label, value, goal } = props;
  const part = goal > 0 ? Math.min(value / goal, 1) : 1;
  return (
    <Box className="Meter">
      <Box className="Meter__text">
        <span>{label}</span>
        <span>
          {amount(value)} of {amount(goal)}
        </span>
      </Box>
      <Box className="Meter__bar">
        <Box
          className={`Meter__fill${part >= 1 ? ' Meter__fill--full' : ''}`}
          style={{ width: `${part * 100}%` }}
        />
      </Box>
    </Box>
  );
};

/** One thing in a list: its picture, its name, a line about it and what can be done with it. */
export const Line = (props: {
  icon?: string;
  iconColor?: string;
  name: ReactNode;
  text?: ReactNode;
  buttons?: ReactNode;
  children?: ReactNode;
}) => (
  <Box className="Line">
    {!!props.icon && (
      <Box className="Line__icon">
        <Icon name={props.icon} color={props.iconColor} />
      </Box>
    )}
    <Box className="Line__main">
      <Box className="Line__name">{props.name}</Box>
      {!!props.text && <Box className="Line__text">{props.text}</Box>}
      {props.children}
    </Box>
    {!!props.buttons && <Box className="Line__buttons">{props.buttons}</Box>}
  </Box>
);

/** What a list says while it is empty. */
export const Nothing = (props: { children: ReactNode }) => (
  <Box className="Nothing">{props.children}</Box>
);

export const Chip = (props: {
  tone?: 'good' | 'bad' | 'quiet';
  children: ReactNode;
}) => (
  <span className={`Chip${props.tone ? ` Chip--${props.tone}` : ''}`}>
    {props.children}
  </span>
);

/** 25000 as "25,000". */
export const amount = (value: number) =>
  `${Math.round(value || 0)}`.replace(/\B(?=(\d{3})+(?!\d))/g, ',');

export const plural = (count: number, one: string, many = `${one}s`) =>
  `${amount(count)} ${count === 1 ? one : many}`;

/** The first letter as a capital, and the names in the rest left as they are. */
export const sentence = (text: string) =>
  text ? text.charAt(0).toUpperCase() + text.slice(1) : '';
