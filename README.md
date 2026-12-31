<p align="center">
  <img src="Something/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="160" alt="The app icon of Something: a small robot behind a search bar">
</p>

# Something

Something is a keyboard launcher for macOS, inspired by [anything.el](https://github.com/emacs-jp/anything) of Emacs.
Press Command-Shift-X, type a few letters, and press Return to open a window, an application, a repository, or a file.
The same field also calculates, converts, translates, and captures tasks into Org files.

A small robot balances on its wheel next to the launcher while you type.

## Install

There is no prebuilt download yet, so build the app from source.
You need the following:

- macOS 15.4 or later
- Xcode 16.3 or later
- [mise](https://mise.jdx.dev), which installs the other build tools

1. Clone the repository and install the tools:

   ```bash
   git clone https://github.com/garaemon/Something.git
   cd Something
   mise trust
   mise install
   ```

2. Optional: to keep the macOS permissions across rebuilds, sign the app with your Apple development team ID:

   ```bash
   echo 'DEVELOPMENT_TEAM = <your team ID>' > Configs/Local.xcconfig
   ```

   Without this file, macOS asks for the permissions again after every rebuild.

3. Build the app and copy it to the Applications folder:

   ```bash
   mise run build-release
   cp -R build/Build/Products/Release/Something.app /Applications/
   open /Applications/Something.app
   ```

To try the app without installing it, run `mise run run`.

### Permissions

macOS asks for these permissions when a feature first needs them:

| Permission | Used for |
| --- | --- |
| Accessibility | Listing windows, reading the selected text, pasting into other applications, and hot keys that tell the left modifier from the right |
| Documents and Downloads folders | Listing your files |
| Notifications | Reminding you of tasks |

## Use the launcher

Press Command-Shift-X in any application to open the launcher, and type words in any order to narrow the list.
The launcher closes when it loses focus.

| Key | Action |
| --- | --- |
| Up / Down, or C-p / C-n | Move the highlight |
| Return | Run the default action of the row |
| Tab, or C-z | List the other actions of the row |
| Command-Return | Add the query as a task |
| Command-L | Show the query in large type, for example to read a complex kanji |
| Esc, or C-g | Go back, or close the launcher |

### What to type

| Type | To |
| --- | --- |
| The name of a window, an application, a git repository, or a file | Open it |
| `10 + 30` | Calculate |
| `10 km in miles` | Convert units |
| `100 usd in jpy` | Convert currencies |
| `5pm pst in jst`, `now in jst` | Convert time zones |
| `emoji heart`, `:heart` | Find an emoji and paste it |
| `d serendipity` | Look up a word with a language model |
| `proofread i has a pen` | Correct English text with a language model |
| `translate good morning` | Translate text with a language model |
| `buy milk tomorrow 9am`, then Command-Return | Add a task with a date |
| `todo` | List the open tasks |
| `record`, `capture` | Record the screen, or copy a screenshot to the clipboard |
| `scratch` | Open the Python scratch window |
| `settings` | Open the settings |
| Anything else | Search Google or ask Google AI Mode |

By default, the launcher lists repositories under `~/ghq`, where [ghq](https://github.com/x-motemen/ghq) puts them, and files under `~/Downloads` and `~/Documents`.
You can change the folders in the settings.

## Features

### Language model commands

The dictionary, Proofread English, and Translate send your text to an OpenAI-compatible server, such as [Ollama](https://ollama.com) or [LM Studio](https://lmstudio.ai).
The default server is Ollama on your Mac, so the text stays there unless you enter the address of another server.

To set up Ollama:

1. Install Ollama, and download a model:

   ```bash
   ollama pull gemma3
   ```

2. Type `settings` in the launcher, and pick the model in the **Language Model** section.

To work on text in another application, select the text, open the launcher, and type `d`, `proofread`, or `translate` alone.
Proofread English highlights what changed. Press Return to paste the result over the selection.

The settings let you change the shortcut and the prompt of Proofread English and Translate, and the two languages that Translate uses.

### Tasks in Org files

Something appends each new task as a `TODO` heading to the [org-roam](https://github.com/org-roam/org-roam) daily note of the day, `~/org/org-roam/daily/YYYY-MM-DD.org`.
You can change `~/org` in the settings. Emacs does not have to run.

- Dates work in English and Japanese, such as `tomorrow 9am`, `in 2h`, `明日9時`, and `来週の金曜`. The date becomes the `SCHEDULED` line of the task.
- A task with a time shows a macOS notification at that time, while Something is running.
- Return on a listed task opens it in Emacs. While an Emacs server is running, press Tab to mark the task as done or move it to tomorrow.

Turn on `global-auto-revert-mode` in Emacs, so that an open daily note shows the tasks that Something adds.

### Quicklinks

A quicklink opens a URL by name. `{query}` in the URL stands for the words after the name.
For example, with the following quicklink, `gh launcher` searches GitHub for "launcher":

```json
[
  {"name": "gh", "url": "https://github.com/search?q={query}"}
]
```

Add quicklinks in the settings, or edit `~/Library/Application Support/Something/quicklinks.json`.

### Python scratch

The scratch window runs Python and writes the results under your code, like the `*scratch*` buffer of Emacs:

```python
prices = [120, 250, 80]
sum(prices)
# => 450
```

| Key | Action |
| --- | --- |
| C-j | Run the block at the cursor |
| C-c C-c | Run every block |
| C-c C-k | Reset the interpreter |

Blank lines separate blocks. The window saves your text automatically.
The interpreter is [pocketpy](https://github.com/pocketpy/pocketpy), which covers most of the Python language but not the packages of CPython, such as NumPy.

### Hot keys

You can add more global hot keys in the settings. A hot key can do one of the following:

- Open the launcher, the scratch window, or the settings.
- Open an application. Pressing it again switches between the windows of the application.
- Run Proofread English or Translate on the selected text.

Turn on **Left/Right** to use only one side of a modifier, such as Right Shift + E.

## Network access

Something contacts these services:

- [Frankfurter](https://frankfurter.dev), to download exchange rates when the app starts and when the rates are over 6 hours old. The request contains none of your data.
- The language model server in your settings, when you run a language model command or load the list of models.

Web searches and quicklinks open in your browser or another application.

## Development

```bash
mise run build    # Generate the Xcode project and build the app
mise run test     # Run the unit tests
mise run format   # Format the Swift code
mise run lint     # Run every linter
```

XcodeGen generates `Something.xcodeproj` from `project.yml`, so change `project.yml` instead of the project settings in Xcode.

- [CLAUDE.md](CLAUDE.md) describes every build task, the architecture, and the rules for pull requests.
- [STYLE_GUIDE.md](STYLE_GUIDE.md) describes the Swift style.

## License

Something is available under the [Apache License 2.0](LICENSE).
The app also includes [pocketpy](ThirdParty/pocketpy/LICENSE) under the MIT License, and [Unicode emoji data](ThirdParty/unicode-emoji/UNICODE-LICENSE.txt) under the Unicode License.
