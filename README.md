<div align="center">
<img src="Support/icon.png" width="112" alt="">

# Puggle Browser

**A small macOS browser in black and white.**
</div>

Favorites and tabs are on the left, and the page lies on a plain frame like a card. It is written in SwiftUI on WebKit,
without dependencies, and shares its look with [Puggle Harness](https://github.com/pugglehq/puggle-harness).

It is a proof of concept: there are no extensions, no passkeys and no saved passwords.

- **From the keyboard.** A new tab is a palette of closed tabs, frequent pages and your history.
- **Private.** Private tabs keep their data in memory alone. Site icons come from the sites themselves, never from a third
  party.
- **Yours to arrange.** Tabs on the side or at the top, the address bar in either, and a sidebar that hides until the
  pointer reaches the edge.

## Install

There are no downloads yet, so build it. You need macOS 26 or later, with Xcode in `/Applications`.

```sh
git clone https://github.com/pugglehq/puggle-browser.git
cd puggle-browser
./build.sh && open "build/Puggle Browser.app"
```

The app is signed for your own Mac and not notarized. To make it your default browser, open Settings (`⌘,`) › General.

## Keys

| Key | |
| --- | --- |
| `⌘T` / `⌘W` | Open or close a tab |
| `⇧⌘N` | New private tab |
| `⇧⌘T` | Reopen the last closed tab |
| `⌘L` | Enter an address or a search |
| `⌘D` | Add the page to the favorites, or remove it |
| `⌘[` / `⌘]` | Back and forward |
| `⇧⌘[` / `⇧⌘]` | Previous and next tab |
| `⌘R` / `⌘.` | Reload and stop |
| `⌘F` | Find in the page, then `⌘G` / `⇧⌘G` for the next and previous result |
| `⌘+` / `⌘-` / `⌘0` | Zoom in, zoom out, actual size |
| `⌃⌘S` | Show or hide the sidebar |
| `⌘Y` | History |
| `⌥⌘L` | Downloads |
| `⌘P` | Print |
| `⌘`-click | Open a link in a tab in the background |
| `⌥`-click | Download a link |

## How it behaves

**Tabs** come back at the next launch with their history, and load when you first look at them. Turn this off in Settings ›
General. Drag them to change their order, or onto a favorite's tile to add one. A page can open a tab only in answer to a
click or a key.

**Return opens what you typed**, never a page that was guessed. Use `↑` and `↓` to choose a suggestion.

**History** has one entry per page and is kept for a year, in
`~/Library/Application Support/dev.puggle.browser/History.store`. Clear it, and the data of sites, by period or site
by site in Settings › Privacy.

**Private tabs** leave no history and no cookies on disk. What they share is forgotten when the last one closes. Sites and
your network can still see your visit.

**Downloads** go to the Downloads folder and never replace a file. Each is marked as coming from the Internet, so macOS
checks it when you open it.

**Camera and microphone:** the site asks first, then macOS asks once for the app. Since the app is signed on your Mac,
macOS may ask again after a build.

**Search** uses DuckDuckGo at first. Google, Bing, Qwant, Ecosia and Brave Search are in Settings.

## The code

| | |
| --- | --- |
| `Model/Address` | Turns what is typed into a URL or a search |
| `Model/Browser` | The tabs and the chosen one |
| `Model/BrowserTab` | A `WKWebView` and its observable state. `+WebKit` has the delegates |
| `Model/History`, `Model/SiteData` | The history (SwiftData), and the data of sites (WebKit) |
| `Model/Palette` | What a new tab and the address field offer |
| `Views/` | The window, the sidebar, the address field, the start page. `Theme` has the colors and `Icon` the icons |
| `Support/PuggleBrowser.icon` | The app's icon, to edit in Icon Composer |

## Contribute

Issues and pull requests are welcome. For a large change, open an issue first. Run the tests with:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

At every push to `main`, GitHub Actions builds and tests the app, and keeps it for 14 days.

## License

[MIT](LICENSE)
