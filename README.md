# capslight

Your Mac's Caps Lock light, now telling you when [T3 Code](https://t3.codes) is done.

You send an agent off, switch to another app, and forget about it. When it needs you, the Caps Lock light **blinks three times and stays on until you go back to T3 Code**.

It lights up when:

- a task finishes
- a task fails
- a thread is waiting for your answer or approval

It stays quiet for sub-agents, tasks you stop yourself, threads that already have another message running, and anything that happens while T3 Code is the app in front.

## Install

You need a Mac whose keyboard has a Caps Lock light, and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/heyitsR1/capslight.git
cd capslight
./install.sh
```

The light blinks once it is installed. To see it again:

```sh
~/.local/bin/capslight test
```

Remove it with `./uninstall.sh`.

## Good to know

- **No permissions.** It does not ask for Accessibility or Input Monitoring, and it does not read your keys.
- **No network.** It reads T3 Code's local database (`~/.t3/userdata/statev2.sqlite`), read-only, every 2 seconds. It writes a small log with thread titles to `~/Library/Logs/capslight.log`.
- **Caps Lock still works.** The light shares its job, though. If you never use Caps Lock, make the key something useful in System Settings → Keyboard → Keyboard Shortcuts → Modifier Keys. Mine is Escape.
- **It can break.** T3 Code's database is not a public API, and the light is set with a private macOS call. If the light stops working after an update, check the log and open an issue.

Tested on T3 Code (Beta), macOS 26.7, on an Apple silicon MacBook's built-in keyboard. Other setups may work; tell me if yours does.

It is one Swift file: [`main.swift`](main.swift). `./test.sh` runs it against a fake database.

Not affiliated with T3 Code. MIT license.
