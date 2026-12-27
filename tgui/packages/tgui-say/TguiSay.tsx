import { FormEvent, KeyboardEvent, useEffect, useRef, useState } from 'react';
import { dragStartHandler } from 'tgui/drag';
import { isEscape, KEY } from 'tgui-core/keys';

import { Channel, ChannelIterator } from './ChannelIterator';
import { ChatHistory } from './ChatHistory';
import { HINTS, linesFor } from './constants';
import { windowClose, windowOpen, windowSet } from './helpers';

/**
 * The bar people talk in. The game opens it by a key, without waiting for the
 * server; speech_bar.dm is the server's side.
 */
export function TguiSay() {
  const innerRef = useRef<HTMLTextAreaElement>(null);
  const channels = useRef(new ChannelIterator());
  const history = useRef(new ChatHistory());
  const isOpen = useRef(false);

  const [channel, setChannel] = useState<Channel>('Say');
  const [older, setOlder] = useState(0);
  const [maxLength, setMaxLength] = useState(1024);
  const [value, setValue] = useState('');
  const lines = linesFor(value);

  function clear(): void {
    history.current.reset();
    channels.current.reset();
    setChannel('Say');
    setOlder(0);
    setValue('');
  }

  function handleClose(): void {
    isOpen.current = false;
    innerRef.current?.blur();
    windowClose();
    clear();
  }

  function handleEnter(): void {
    if (value.trim()) {
      history.current.add(value);
      Byond.sendMessage('entry', {
        channel: channels.current.current(),
        entry: value,
      });
    }
    handleClose();
  }

  function handleNextChannel(): void {
    setChannel(channels.current.next());
    Byond.sendMessage('speaking', { visible: channels.current.isVisible() });
    innerRef.current?.focus();
  }

  /** Up and down go through what was said before. */
  function handleArrowKeys(direction: KEY.Up | KEY.Down): void {
    const said = history.current;
    if (direction === KEY.Up) {
      if (said.isAtLatest() && value) {
        said.saveTemp(value);
      }
      const older = said.getOlderMessage();
      if (older) {
        setValue(older);
      }
    } else {
      setValue(said.getNewerMessage() || said.getTemp() || '');
    }
    setOlder(said.getIndex());
  }

  function handleInput(event: FormEvent<HTMLTextAreaElement>): void {
    setValue(event.currentTarget.value);
  }

  function handleKeyDown(event: KeyboardEvent<HTMLTextAreaElement>): void {
    if (event.getModifierState('AltGraph')) return;

    switch (event.key) {
      case KEY.Up:
      case KEY.Down:
        event.preventDefault();
        handleArrowKeys(event.key);
        break;

      case KEY.Enter:
        event.preventDefault();
        handleEnter();
        break;

      case KEY.Tab:
        event.preventDefault();
        handleNextChannel();
        break;

      default:
        if (isEscape(event.key)) {
          handleClose();
        }
    }
  }

  useEffect(() => {
    Byond.subscribeTo('props', (data: { maxLength: number }) =>
      setMaxLength(data.maxLength),
    );
    Byond.subscribeTo('open', (data: { channel: Channel }) => {
      setTimeout(() => innerRef.current?.focus(), 0);
      channels.current.set(data.channel);
      setChannel(data.channel);
      isOpen.current = true;
      windowOpen(data.channel);
    });
  }, []);

  // A closed bar is left alone, so that it does not show while the game loads.
  useEffect(() => {
    if (isOpen.current) {
      windowSet(lines);
    }
  }, [lines]);

  return (
    <div className={`Bar Bar--${channel}`} onMouseDown={dragStartHandler}>
      <button
        className="Bar__channel"
        onClick={handleNextChannel}
        tabIndex={-1}
        type="button"
      >
        {older ? `${older} back` : channel}
      </button>
      <textarea
        autoCorrect="off"
        className="Bar__text"
        maxLength={maxLength}
        onInput={handleInput}
        onKeyDown={handleKeyDown}
        onMouseDown={(event) => event.stopPropagation()}
        placeholder={HINTS[channel]}
        ref={innerRef}
        rows={lines}
        spellCheck={false}
        value={value}
      />
    </div>
  );
}
