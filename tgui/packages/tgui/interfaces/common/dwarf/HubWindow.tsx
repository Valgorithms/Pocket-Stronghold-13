import { ReactNode } from 'react';
import { Box, Icon } from 'tgui-core/components';

import { Window } from '../../../layouts';

export type HubPage = {
  id: string;
  name: string;
  icon: string;
  /** One line under the page's name on what it is for. */
  hint?: string;
};

export type HubGroup = {
  name: string;
  pages: HubPage[];
};

/** A number beside a page's name. An urgent one is red. */
export type HubBadge = {
  count: number;
  urgent?: boolean;
};

type Props = {
  title?: string;
  width?: number;
  height?: number;
  groups: HubGroup[];
  page: string;
  onPage: (id: string) => void;
  badges?: Record<string, HubBadge>;
  place: string;
  placeText?: ReactNode;
  foot?: ReactNode;
  headButtons?: ReactNode;
  children?: ReactNode;
};

/** One window for many pages: a menu down the left side, the chosen page beside it. */
export const HubWindow = (props: Props) => {
  const { groups, page, badges = {} } = props;
  const chosen = groups
    .flatMap((group) => group.pages)
    .find((entry) => entry.id === page);
  return (
    <Window
      theme="dwarf"
      title={props.title}
      width={props.width || 880}
      height={props.height || 660}
    >
      <Window.Content>
        <Box className="Hub">
          <Box className="Hub__menu">
            <Box className="Hub__place">
              <Box className="Hub__placeName">{props.place}</Box>
              {!!props.placeText && (
                <Box className="Hub__placeText">{props.placeText}</Box>
              )}
            </Box>
            {groups.map((group) => (
              <Box key={group.name}>
                <Box className="Hub__group">{group.name}</Box>
                {group.pages.map((entry) => {
                  const badge = badges[entry.id];
                  return (
                    <button
                      key={entry.id}
                      type="button"
                      className={`Hub__page${entry.id === page ? ' Hub__page--chosen' : ''}`}
                      title={entry.name}
                      onClick={() => props.onPage(entry.id)}
                    >
                      <Box className="Hub__pageIcon">
                        <Icon name={entry.icon} />
                      </Box>
                      <Box className="Hub__pageName">{entry.name}</Box>
                      {!!badge?.count && (
                        <Box
                          className={`Hub__badge${badge.urgent ? ' Hub__badge--urgent' : ''}`}
                        >
                          {badge.count}
                        </Box>
                      )}
                    </button>
                  );
                })}
              </Box>
            ))}
            {!!props.foot && <Box className="Hub__foot">{props.foot}</Box>}
          </Box>
          <Box className="Hub__main">
            <Box className="Hub__head">
              <Box className="Hub__headText">
                <Box className="Hub__headName">{chosen?.name || ''}</Box>
                {!!chosen?.hint && (
                  <Box className="Hub__headHint">{chosen.hint}</Box>
                )}
              </Box>
              {props.headButtons}
            </Box>
            <Box className="Hub__body" key={page}>
              {props.children}
            </Box>
          </Box>
        </Box>
      </Window.Content>
    </Window>
  );
};
