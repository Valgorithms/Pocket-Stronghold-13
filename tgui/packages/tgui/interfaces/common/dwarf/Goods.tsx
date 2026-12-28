import { ReactNode, useState } from 'react';
import { Box, Input } from 'tgui-core/components';

import { Picture } from './Catalogue';
import { Nothing, sentence } from './parts';

/** One kind of goods in a list: its picture, its name, what to know about it and what to do with it. */
export const Good = (props: {
  picture?: string;
  name: string;
  /** Small words after the name. */
  notes?: ReactNode;
  text?: ReactNode;
  chosen?: boolean;
  buttons?: ReactNode;
}) => (
  <Box className={`Good${props.chosen ? ' Good--chosen' : ''}`}>
    <Picture className="Good__picture" data={props.picture} />
    <Box className="Good__main">
      <Box className="Good__name">
        {sentence(props.name)}
        {props.notes}
      </Box>
      {!!props.text && <Box className="Good__text">{props.text}</Box>}
    </Box>
    <Box className="Good__buttons">{props.buttons}</Box>
  </Box>
);

/** From how many kinds on a list can be searched. */
const LONG = 10;

/** A list of goods with a heading, and a search line once it is long. */
export const Goods = <T extends { name: string }>(props: {
  title: string;
  goods: T[];
  empty: string;
  children: (good: T) => ReactNode;
}) => {
  const { title, goods, empty, children } = props;
  const [search, setSearch] = useState('');
  const long = goods.length >= LONG;
  const shown = goods.filter(
    ({ name }) =>
      !long || !search || name.toLowerCase().includes(search.toLowerCase()),
  );
  return (
    <Box className="Goods">
      <Box className="Goods__head">
        <Box className="Goods__title">{title}</Box>
        {!!long && (
          <Input
            className="Goods__search"
            placeholder="Search"
            value={search}
            onChange={setSearch}
          />
        )}
      </Box>
      <Box className="Goods__list">
        {shown.map(children)}
        {!shown.length && (
          <Nothing>{goods.length ? 'Nothing by that name.' : empty}</Nothing>
        )}
      </Box>
    </Box>
  );
};
