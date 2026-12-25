---
name: ps13-civ13-core-and-discord
description: Integration boundaries and wire contracts for Pocket Stronghold 13's civ13-core submodule and Civilizationbot (Centurion) Discord integration - selective tgstation.dme includes, global-init hook registration, loopback agent_control topic API, account keys, approved links, and webhook endpoints. Use when touching core/ integration, core_hooks.dm, bot_bridge.dm, discord_play_agent.dm, or Discord bot contracts.
---

# `civ13-core` and Discord integration

## Hard `tgstation.dme` boundary

- **NEVER** include `core_base.dme` or `core_timers.dme` in `tgstation.dme`.
- Use selective `#include "core\..."` entries in `tgstation.dme` for only the
  modules PS13 actually uses (`agent`, `discord`, `host`, `limbs`, `hooks`).
- Keep `/tg/station` topic routing enabled with
  `#define CORE_AGENT_API_EXTERNAL_TOPIC 1` in `code/__DEFINES/shared_core.dm`
  so `agent_control` routes through `/datum/world_topic/agent_control`.
- Change shared core code in `valzargaming/civ13-core`, then bump the `core/`
  submodule pointer in PS13; never edit `core/` in place.

## Hook registration

Register PS13's core subtypes at **global initialization**, never inside
`/world/New()`, so singletons queried before `/world/New()` receive PS13's
overrides:

```dm
GLOBAL_VAR_INIT(ps13_core_hooks_set, ps13_core_hooks_choose())
```

Defined in `dwarfs/code/modules/hosting/core_hooks.dm`, setting:
`core_hook_type`, `discord_bridge_type`, `discord_voice_type`,
`host_countdown_type`, and `agent_api_type`.

## Bot ownership

- `Valgorithms/PS13-Bot` is deprecated and archived.
- All PS13 Discord features live in `Valgorithms/Civilizationbot` (Centurion).

## Shared wire contract

- **Loopback `world/Topic` (`agent_control=1`):**
  - Handler `/datum/world_topic/agent_control` MUST keep `private = TRUE` and
    `log = FALSE` so tokens are never logged.
  - Loopback-only (`127.0.0.1`) by default unless `allow_address` is explicitly
    configured in `config/agent-control.txt`.
  - Support `swift=1` response padding to >= 4200 bytes (leave `swift=0`
    unpadded).
  - Required scope: `discord_bridge`.
  - Actions: `discord_view`, `fortress_summary`, `fortress_orders_list`,
    `fortress_orders_post`, `fortress_orders_cancel`.
- **Account keys and link mapping:**
  - Accept lowercase BYOND ckeys (`^[a-z0-9]{1,32}$`) and `d:<DiscordID>` keys.
  - Load `ckey = discord_id` pairs from `SQL/approved.txt` via
    `discord_link_load_approved()` and resolve via `discord_link_resolve_ckey()`.
- **Bot webhooks (`POST`, `Content-Type: application/json`, `X-Webhook-Key` header):**
  - `/webhook/fortress/discord_verify`
  - `/webhook/fortress/discord_link`
  - `/webhook/fortress/discord_entry`
  - `/webhook/fortress/player_notice` (kinds: `died`, `hurt`, `siege`,
    `megabeast`, `caravan`, `order_filled`, `restart`; normalize text with
    `ps13_notice_plain_text()`).
  - Never put the webhook key in the URL.
