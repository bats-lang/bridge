# bridge

## Comments name their area by keyword

A comment states its reason in one line and names the area by keyword; the detail lives in this file: search it for the keyword before changing the code.

## Primitives only

bridge's JS offers generic DOM and platform primitives only; what to do
with them (which attributes, which roles, when) is the app's, in Bats.
A DOM primitive is an operation of the stream `dom_flush` applies,
addressed by element id like the others (CLONE_NODE copies an element
and nothing more: what the copy keeps is set by the app's own
operations on its id).

## Every outcome is distinct, and the unexpected is said as such

(bats-lang/quire#334: a Google error that ended the consent screen
reached the app as the reader backing out, and the app said nothing
useful.)

* An atom answers each outcome its platform documents with a
  constructor of its own, decoded once from what JS gives (for
  google_authorize: `AuthorizeRefused` with a `google_status`,
  `AuthorizeCanceled`, `ConsentShowing`, `AuthorizeUnavailable`). One
  outcome is never folded into another.
* Anything the atom does not recognise is an explicit `...Unexpected`
  constructor carrying which case it was as a datatype (for
  google_authorize, `google_unexpected`), with the answer as JS wrote
  it. So is an answer the atom's types rule out (for google_authorize,
  the plugin's `INVALID_OPTIONS`).
* What a call cannot take is unrepresentable in the atom's type:
  google_authorize takes `google_scopes(t)` of at least one
  `google_scope`, each made only by `google_scope_of` (printable
  ASCII), and a token or an account as a `google_text` (printable
  ASCII), made by `google_text_of` or decoded from an answer; the
  scopes an answer grants are a `google_granted`, which no call takes.
* The atom's dynamic test passes through every constructor,
  `...Unexpected` included, with a stand-in for the platform. The app
  matches every answer with `case+` and handles each constructor
  visibly (quire's CLAUDE.md).

## An atom's JS only writes the answer down

How google_authorize takes a platform's answer (bats-lang/quire#334),
and the rule for an atom's answers:

* JS decides nothing. It looks the plugin up, reads the call's arguments
  and calls the method in one try; what came back, resolved or rejected,
  or what threw, it writes as text in a try of its own: `JSON.stringify`
  with a replacer that writes an Error as its own properties and its
  name and a BigInt as its digits; when that throws or gives nothing,
  `String` of it; when that throws too, its type; nothing for undefined.
  When the text cannot be kept, its type is kept instead, and when that
  cannot be either, nothing. The answer code says where the call was
  (resolved, rejected, which step threw, or a method that returned no
  promise) and how the text was written. The check that the plugin is
  there answers the same way when its lookup throws.
* Bats reads the text with the json package and decides there, with
  `case+`: each outcome the platform documents, and each case it does
  not recognise, which keeps the text (as UTF-8, as TextEncoder writes
  it: a lone surrogate, which only the String form can hold, becomes
  U+FFFD). A text over 1 MiB is kept as its whole length and its first 1
  MiB, whatever its form: a case of its own, or, with an answer code JS
  never gives, kept so by that case. An outcome that came with a text
  keeps it (for google_authorize, `Authorized` and `NotAuthorized` too),
  so a field the atom does not read is not dropped.
* A credential in a kept text (an access token) is kept; the app hides
  it where it shows the text.
* The atom's dynamic test plays the documented answers, a fixed list of
  nasty ones (values JSON has no form for, throwing getters and Proxy
  traps, cycles, huge and odd strings, thenables, answers at and just
  over the cap, a lookup, arguments and method that throw, a method that
  returns no promise, a text that cannot be kept), answers JS never
  gives, and a fuzz from a fixed seed, and checks that every call
  settles once with a known outcome, and every unexpected one keeps its
  text or is a case that has none. Where the output would hold the
  engine's own wording (a revoked Proxy's message), it names it instead.

## Platform (bats-lang/bridge#191, for quire#688)

`platform_read` (platform.bats) says the engine, the operating system and the app
shell a page runs in, and `platform_available` whether there is a `navigator`.
Primitives only: bridge reports, the app (quire) maps it to a look.

* **What JS writes down** (`batsJsPlatformFact`, one call for each fact, no
  decision): `navigator.userAgent`, `navigator.userAgentData.platform`,
  `navigator.platform`, `navigator.maxTouchPoints` (a number, written as its
  digits) and `Capacitor.getPlatform()`. Each is a `platform_fact`: its text,
  absent (undefined), a read that threw (what, as text), a value that is not a
  string (what, as text), or a code JS never gives. Bats decodes once, with
  `case+`, into `engine_reading` (Blink, WebKit, Gecko), `os_reading` (Android,
  Ios, IpadOs, MacOs, Windows, Linux, ChromeOs) and `shell_reading` (Browser,
  App of Ios or Android, WebView), each with an `...Unexpected` that keeps its
  source and the fact (`OsUnexpected` keeps all five facts that were read, and
  its source is where the answer came from: maxTouchPoints when the count is no
  count, else the last of navigator.platform, userAgentData.platform and the
  user agent that gave a text; every `platform_source` is made by some input). Tokens are searched in the first 2048 bytes of a text
  (a longer user agent with its token past that is Unexpected, with its whole
  text kept); the reading is linear (the facts hold blobs), freed by `case+ ~`
  or `platform_free`.
* **Reliability, by signal** (MDN's browser-detection guide; the UA-CH pages;
  Ionic, Framework7 and Flutter decide by operating system with an override,
  none by engine):
  * the user agent: present in every engine; tokens `Firefox/` (Gecko),
    `Chrome/` (Blink: Edge, Opera, Samsung and Android WebView carry it),
    `AppleWebKit/` without `Chrome/` (WebKit); `CriOS/`, `FxiOS/` and
    `EdgiOS/` are WebKit because every iOS browser draws with WebKit (Apple's
    rule; in the EU an alternative engine is possible since iOS 17.4, and its
    user agent decides then). Chrome's reduced user agent keeps the family
    (`Android`, `Windows NT`, `Macintosh`, `X11; Linux`, `CrOS`) and freezes
    the version. Spoofable, which is fine: we report what the platform says.
  * `navigator.userAgentData.platform`: Blink only (Firefox and Safari have no
    `userAgentData`), secure contexts only, experimental. Used as the second
    word for the system when the user agent names none.
  * `navigator.platform`: deprecated but present in every engine (`Win32`,
    `MacIntel`, `Linux x86_64`, `iPhone`); the third word.
  * `navigator.maxTouchPoints`: an iPad in its desktop mode sends a Macintosh
    user agent and `MacIntel`, and reports 5; a Mac reports 0. A Macintosh with
    more than one is `IpadOs`; none, one, or absent is `MacOs`; a value that is
    no count of at most 6 digits is `OsUnexpected` from `SourceTouchPoints`
    (not folded into a Mac).
  * `Capacitor.getPlatform()`: `ios`, `android` or `web` in a Capacitor app;
    reliable there, absent elsewhere. `window.webkit.messageHandlers` is not
    read: it exists only if the shell registers handlers, and Capacitor, which
    does, answers the same question through `getPlatform()`. `is_native_platform`
    (app.bats) is Capacitor's `isNativePlatform()` and only a bool, so it is
    not enough: this atom tells the system and a WebView apart.
  * a WebView without Capacitor: an Android WebView's user agent has `; wv)`;
    a WKWebView's has `AppleWebKit/` and no `Safari/` (Safari and the iOS
    browsers all carry `Safari/`). An app can set its user agent, then the page
    looks like a browser: that is what the platform says.
  * feature probes (CSS `@supports`, `window.chrome`, API presence): not used.
    They tell what an engine implements today, change with every release, and
    the Blink-with-WebKit-tokens spoof of an e2e test would defeat them; the
    tokens are the documented, stable signal.
* **X11 is not Linux**: only `Linux` names Linux. User agents of FreeBSD,
  OpenBSD and SunOS say `X11` and no `Linux`, so they are `OsUnexpected` (with the
  texts kept), never folded into `OsLinux`; `tests/dynamic/platform-read` plays them.
* **Two forms of the bridge (the overlap rule, bridge#253)**: the JS that carries
  the platform atom is larger than the old bound of `produce_bridge`,
  `produce_bridge_app` and `emit_js_all`, so those keep their old bounds and emit
  the bridge without the platform atom (deprecated, removal bridge#253), and
  `produce_bridge_platform`, `produce_bridge_app_platform` and
  `emit_js_all_platform` are beside them with the larger bounds. The emitters are
  shared (the platform section and its three imports are the only difference), so
  nothing is duplicated. An app that reads the platform generates its bridge with
  the platform forms (pwa's `create_pwa` still calls the old one; moving it is
  pwa's, in a pull request of its own). `tests/dynamic/old-bridge` calls the old
  forms and `tests/static/accept/produce-bridge-old-bound` their old bounds.
* **The desktop environment** (GNOME, KDE) is not readable from a page: no
  browser API reports it, the user agent says `X11; Linux` for all of them. So
  there is no field for it; an app that wants an Adwaita look needs a setting.
* **Testing each case**: Playwright's context options set `userAgent`,
  `isMobile` and `hasTouch` (device presets such as `iPhone 13` set all three);
  they do not set `navigator.platform` or `userAgentData`, which an
  `addInitScript` overrides. `tests/dynamic/platform-read` stands in for all five
  facts in jsdom and plays every constructor, the nasty facts (none, empty, not a
  string, a read that throws, a text over the 2048 read, a lone surrogate, a touch
  count that is no count) and the answers JS never gives.
* **Not decided here**: which look a platform gets (quire#688).

## Media play (bats-lang/bridge#292, for quire#450; keyword: media-play)

`listen_media_play` (media_play.bats) tells the app which `<audio>` or `<video>` started to play,
so it can pause its other sound. A press on native controls need not reach the page, and `play`
does not bubble, so JS listens once in the capture phase on the document (as image_error does,
bridge#277) and `media_play_available` says whether there is a document. One listener at a time.

* **What JS writes down** (no decision): a code byte, then bytes: 1 audio and 2 video, then the
  element's id; 3 audio and 4 video with no id; 5 any other target, then its `localName` (empty
  for a target that is not an element). Bats decodes once with `case+`: `MediaPlayed` (kind, blob),
  `MediaPlayedNoId` (kind), `MediaPlayNotMedia` (blob), and the unexpected: `MediaPlayNothing` (no
  bytes at all) and `MediaPlayUnexpected` (the code, a code JS never gives, with the blob). The blob
  keeps its code byte; `media_id_len` and `media_id_read` read what follows it.
* **Two forms of the bridge (the overlap rule)**: `produce_bridge_media_play`,
  `produce_bridge_app_media_play` and `emit_js_all_media_play` are the book forms plus this atom,
  with larger bounds (145499, 147499); the book forms keep theirs and `tests/dynamic/old-bridge`
  calls `produce_bridge_book`, `tests/static/accept/produce-bridge-media-play-bound` the bounds.
* **Tests**: `tests/dynamic/media-play` plays every constructor in jsdom (the codes JS never gives
  and no bytes by rewriting the generated JS), `tests/static/accept/media-play-every-case` and
  `reject/media-play-dropped`, `reject/produce-bridge-media-play-old-room`.
* Policy (pausing, which element) is the app's, in Bats.

## External files as outside bytes (bats-lang/bridge#268, for quire#1063; keyword: external outside)

`external_next_outside` (outside.bats) is `external_next` (external.bats) for outside bytes: the
same files (launchQueue, the share target, a URL the native app hands over), answered as
`ExternalOutside` (an `infile_outside` and its name), so `file_read_outside` gives `OUTSIDE_READ` of
what was handed over, or as one constructor for each other way it can end (below).

* **Why the share target counts now**: the service worker (`produce_service_worker`) keeps a POST
  to `share-target` only when it is a navigation (`request.mode === 'navigate'`, which the
  manifest's share_target is). A fetch of the page (`fetch_send`, mode `cors`) is left to the
  network and keeps nothing, so the cache `bats-shared` holds only files the browser was handed.
* **A URL the native app hands over** is fetched by bridge's JS itself (`externalHandOutside`), from
  the delivery JS holds, so the program never names what is fetched; the old form still has the program
  fetch it (`fetch_file`), which is why its file is an ordinary `infile`.
* **Every outcome its own** (the section above on outcomes; `storageSaid`'s form): JS
  (`externalHandOutside`) writes a code: an outside file's handle, -1 the fetch was rejected, -2
  something threw (the body could not be read), -1000 - s the answer's status s is not ok. For the
  codes below 0 it keeps the name and, for -1 and -2, what the fetch was rejected with or what threw
  (`googleSay`'s text), under the call's number (`batsJsExternalOutsideName`,
  `batsJsExternalOutsideText`). Nothing is caught and dropped. Bats decodes once:
  `ExternalStatusOutside` (the status, the name), `ExternalRejectedOutside` and `ExternalThrownOutside`
  (the text, the name), and `ExternalUnexpectedOutside` (the code, the text and the name JS kept) for
  a code JS never gives and for a handle it did not hand out.
* **One queue**: both forms take from the one queue of deliveries, in order; `asking` holds how each
  asker takes a file. The twin's JS (`emit_js_external_outside`, its imports) is in the book, media play
  and outside answer forms only, after the outside section; their bounds are unchanged (the platform
  section's private bound is its exact size, and `_emit_11_head`'s the sum of its parts' bounds,
  which made the room).
* **The old form stays** (`external_next`, its types unchanged; `tests/dynamic/external-files`
  calls it). Nothing is deprecated: an ordinary file is still what an app without book content wants.
* **Tests**: `tests/dynamic/service-worker` (a `fetch_send`-shaped POST of a file is not kept, the
  navigation is), `tests/dynamic/external-outside` (every source through the twin, read with the proof, a
  status of 404, a rejected fetch and a body that cannot be read, and, by rewriting where the
  generated JS hands its code over, a code 9 and a handle 4242 for `ExternalUnexpectedOutside`), `tests/static/reject/outside-read-via-share-target` (`external_next`'s
  file given to `file_read_outside`) with `accept/outside-read-external` as its control.

## Outside answers (bats-lang/bridge#280, #301; keyword: outside answer)

`fetch_outside` (outside.bats) folds a refused scheme, a refused final URL, a network failure and a
throw into `NotFetchedOutside`, and its JS swallows a throw with `catch (e) {}`. `fetch_outside_answer`
is beside it, with every outcome its own, as `storage_persist_answer` and `backup_file_read` are.
This is the fetch piece of #280, written as #301; the open, decompress, store and read twins of the
outside atoms are #280's later pieces.

* **What JS writes down** (`batsJsFetchOutsideAnswer`, book_js.bats): the same GET as the old atom,
  with the same refusals (a URL whose scheme is not http: or https: is not fetched; a body is kept
  only when the final URL is http(s)), and a code: a body's handle (positive, in the outside blob
  table), 0 the scheme refused, -1 the final URL refused, -2 the fetch rejected, -3 something else
  threw (the URL could not be read, the body could not be read). For 0 to -3 the thing concerned
  (the scheme, the final URL, what the fetch was rejected with, what threw) is kept as text under the
  call's number (`googleSay`'s form), an ordinary blob and not an outside one; none when JS could not
  write it. Bats decodes once with `case+`: `FetchBodyOutside`, `FetchSchemeRefusedOutside`,
  `FetchFinalUrlRefusedOutside`, `FetchNetworkFailedOutside`, `FetchThrownOutside`, and
  `FetchUnexpectedOutside` (the code, and the text if JS kept one) for a code JS never gives and for
  a handle it did not hand out. The answer is linear: a consumer takes it with `case+ ~`, one nobody
  takes is freed by promise's dispose.
* **Old form kept (the overlap rule)**: `fetch_outside` and `fetched_outside` keep their types and
  their own JS (`batsJsFetchOutside`, untouched), so a bridge of an older form still serves them;
  `tests/dynamic/outside` and `tests/dynamic/outside-answer` call it. Its removal is bridge#302 (p2),
  not started while a dependent calls it.
* **Two forms of the bridge**: `produce_bridge_outside_answer`, `produce_bridge_app_outside_answer`
  and `emit_js_all_outside_answer` are the media play forms plus the answer section and its two
  imports, with larger bounds (147349, 149349); the forms before keep theirs
  (`tests/static/accept/produce-bridge-outside-answer-bound`, `reject/produce-bridge-outside-answer-old-room`).
* **Tests**: `tests/dynamic/outside-answer` asks each URL of both forms in jsdom and plays every
  constructor: a body, a refused scheme (javascript:, data:), a refused final URL (data:, none), a
  rejected fetch, a throw (a URL the parser refuses), and, by rewriting where the generated JS hands
  its code over, a code 9 and a handle 4242 for `FetchUnexpectedOutside`.
  `tests/static/accept/fetch-outside-answer-every-case`, `reject/fetch-outside-answer-dropped`.

## ATTACH_SHADOW: a shadow root by element id (bats-lang/bridge#363, for quire#1674; keyword: attach-shadow)

`ATTACH_SHADOW [22][host id][root id]` is an operation of `dom_flush`'s stream: it calls
`host.attachShadow({mode: 'open'})`, and the op's second id names the root. Grouping an element's
children under slots costs what a wrapper element costs to lay out and does not change what the
page's selectors match (measured for quire#1674: one highlight in a 5 MB chapter, about 1400 ms
flat, about 70 ms grouped by 120 under a root; `p:first-child` matched 127 paragraphs with
wrapper elements).

* **Primitives only.** Which parents get a root, how the children are grouped (a slot's `name`,
  the children's `slot` attribute) and when, is the app's, in Bats. `div` and `slot` are made by
  CREATE_ELEMENT and the attributes set by SET_ATTR, as they are.
* **The root id is where an operation takes a parent** (CREATE_ELEMENT's parent, REMOVE_CHILDREN's
  element; the root's `innerHTML` is what REMOVE_CHILDREN clears). `document.getElementById` does not
  see into a root, so `getEl` asks the roots the stream attached when the document has no such id; a
  root whose host left the document is forgotten. Not clonable, the platform's default, so
  CLONE_NODE of a host copies no root and its check of a copy (`!!e.shadowRoot`) is unchanged.
* **Every outcome its own.** A host that cannot have a root (a list: `NotSupportedError`) or has one (`NotSupportedError` or `InvalidStateError`, as the engine and the spec of its time have it) is refused by the platform and said by its name; so are no element for the host,
  a host that is a root, a root id that names an element already, and any other error by its name.
  Each is said once for each element with `console.error` (as `tagRefused` and the book operations are), the page is
  as it was, and the rest of the flush goes on. There is no constructor to decode: the stream has no
  answer, so the app learns a refusal only by the element it then finds missing.
* **Two forms of the bridge (the overlap rule).** The section is after the book section and wraps
  `getEl` and `bookOpEnd` by assignment, and the stream's `domOps` (an empty table in every form,
  whose entry 22 the section fills) is what the flush's `default:` consults before it stops at an
  unknown operation. So `produce_bridge_attach_shadow` and `produce_bridge_app_attach_shadow` are
  the package-info forms plus the section (bounds 181037 and 183037, 179787 and 181787 plus 1250);
  the forms before keep their bounds and have no operation 22 (they stop at it as at any unknown
  one). The dom section grew by 97 bytes inside its own bound (12528, 12407 used), the book
  section's bound is untouched.
* **Tests.** `tests/dynamic/attach-shadow` plays a root with a named and an unnamed slot and the
  children each holds (one with no `slot` attribute, one for a slot that is not there), an element
  under a root changed and removed by its id, a root emptied and filled again, every refusal above
  with an operation after each that is still applied (the platform's `InvalidStateError` and another
  error by stand-ins on two hosts, since jsdom makes neither), a copy of a host with no root, and
  an element made under the root of a host that left the page, which is made nowhere; it runs the
  same app through the package-info form, which stops at 22, and checks both bounds.
  `tests/static/accept/produce-bridge-attach-shadow-bound` and
  `reject/produce-bridge-attach-shadow-old-room` pin the bounds.

## Plugin names: only plugins.bats names a plugin (keyword: plugin-names, bridge#296)

The JS gets a Capacitor plugin's name only from the table in `src/plugins.bats` (`put_plugin_call`), so no atom names a plugin the native app does not install. `src/plugin_names.bats` is the check, written in Bats and run by `bats test`: it reads the `.bats` files under a directory but `plugins.bats` and prints each line that has the call text (`capPlugin`, a parenthesis, a single quote) as `path:line: text`, in code, comments and strings alike. `test_no_module_names_a_plugin` runs it over `src/` (nothing may be reported) and `test_fixture_is_refused` over `tests/static/plugin-names`, whose fixture must be. It replaced a `grep` pipeline in `tests/static/run.sh`. The module is test code only: its body is its `$UNITTEST.run(native)` block, which `bats test` and `bats check` emit and a dependent's build does not (PR #300's first CI run: with a `#target native` line, which keeps nothing out of a library's wasm build, every wasm dynamic test failed on file's `fcntl.h`). It names file, a dependency for this module alone; a path longer than the 64 levels of the walk is reported, not entered.

## Adversarial review before merge

No pull request merges before an adversarial review: a comment on the
pull request (its form is below), written by someone other than its
author (another agent or a person). The review first confirms the
pull request's kind from its diff, whatever the author called it.

* **A bug fix** (bridge deviates from its spec: what an atom or opcode
  is documented to do, or the platform API it wraps): the review
  confirms it really is a deviation from the spec, that the fix is
  minimal, and that no capability slipped in: a "fix" that adds or
  widens an atom or opcode, or puts policy in bridge, is reviewed as a
  new capability.
* **A new capability** (an atom or an opcode): the review answers, with
  evidence (code, measurements, the platform API's documentation):
  1. Is there no way to do this with what exists, at reasonable
     performance?
  2. Is this the minimal wrapper? Does it map 1:1 to the platform API?
     Why can it not be broken into smaller atoms? (Always asked; in
     detail when it is not 1:1.)
  3. Does it write to the DOM? Then it must be an opcode of the diff
     stream `dom_flush` applies: writes batch in the stream, in order,
     and a separate call is an extra JS crossing outside the batch's
     order.

  The review analyzes the plausible alternatives and says why each
  would not work. For a DOM clone, say: rebuilding the copy with
  CREATE_ELEMENT per node would be expensive, and a separate JS call
  (`copy_node`) crosses outside the batch, so it is CLONE_NODE in the
  stream.
* **Process, documentation or CI** changes: the review confirms they add
  no capability.

App policy (which attributes, roles, defaults, when) never lives in
bridge's JS: it is the app's, in Bats (bats-lang/pwa#49). A pull request
that puts policy in bridge gets `Verdict: changes needed`.

When the only change since the approving review is a merge of main (keyword: main-merge, bats-lang/bats#426), the review of the new head is not a new adversarial review: run `bats merge-proof <reviewed-sha> <head>` at the root of a checkout of the head and paste the command's output as the head-naming review, inside a comment of the form below (its `Reviewed:` line names the new head in full, its one `Verdict:` line is `Verdict: approved` only when the output is the line `OK: ...`, and the output is plain text, on one line of its own); any other output (`NOT OK: ...`, or hunks alone) is read by the reviewer, who reviews the head as any other change.

### Who reviews, and where

Only a comment by a trusted author counts: its `author_association` is
OWNER, MEMBER or COLLABORATOR. These repositories are public, so anyone
else's comment, approving or not, is ignored; the gate's log names each
review attempt's author and association, and the status says "No review
by a trusted author" with the associations it saw. The reviewer is
another agent or person than the one that wrote the change: all agents
here post from one account, so the review is done by a separate
reviewer agent, named on its `Reviewer:` line.

A review that approves is a comment in the pull request's conversation,
not a formal pull request review and not a line comment. A formal review
by a trusted author can only block:

* its text is read like a comment's (as rendered), ordered with the
  comments by when it was submitted, so a formal review that is the
  newest review attempt makes the gate pending, whatever it says (the
  agents post from the pull request author's account, so their formal
  reviews can only be "Comment" reviews);
* one that requests changes (GitHub's "Request changes") stands, as
  GitHub's own rule does, until it is dismissed, whatever comments
  follow.

### The review comment

The gate reads each comment (and each formal review's text) twice: as written, and as GitHub renders it
(`body_text`, GitHub's own plain text of the comment), so what it judges
is what a reader sees. A comment is a review attempt when one of the
first three non-blank lines of either says "adversarial review", read
loosely: NFKC, no zero-width characters, BOM, combining marks or CR,
lower case, entities, escapes, link targets and marks dropped, digits
read as the letters they look like, any non-ASCII letter standing for
any letter, and up to two letters wrong. The newest attempt decides,
alone; an older one never counts again. It approves only when it is
perfectly formed:

* written, its first line is exactly `## Adversarial review`, and shown,
  its first line is `Adversarial review`;
* written and shown, it has exactly one line with `Verdict:` in it (or
  starting with the word), and that line is exactly `Verdict: approved`
  (or `Verdict: changes needed`): no bold, no indent, no trailing space
  or period, no other words;
* written, it has exactly one line with `Reviewed:` in it (or starting
  with the word), and that line is exactly `Reviewed: <SHA>`, the full
  40-character lowercase SHA of the pull request's head commit it
  reviewed; shown, that line is the same, with the SHA as GitHub
  shortens it (7 digits) or in full;
* written, its letters are ASCII, and it has no invisible (format)
  characters, no combining marks, no code fence (three backticks or
  three tildes, anywhere), no HTML comment, no HTML tag (`<` followed by
  a letter or `/`) and no link or footnote definition (a line starting
  `[…]:`). Reviews use inline code and plain text only.

A verdict is never edited: an edited review counts as no approval, and a
new verdict is a new comment. Anything short of the form above is
pending, whatever it says; the status's description says what is wrong.
Other comments should not say "adversarial review" in their first three
lines: such a comment is an attempt, and as the newest it makes the gate
pending.

### The gate

`.github/workflows/review-gate.yml` sets the commit status
`adversarial-review` on the pull request's head commit (read from the
pull request, exactly 40 lowercase hex digits, three tries): success
only for a perfectly formed, unedited approval of the current head in
the newest attempt by a trusted author, with no standing request for
changes. Anything else is pending, and so is any failure (an API error,
a parse error, any unexpected exit), so an earlier success never
outlives a failed run. A push after an approval turns it back to
pending, until a new review names the new head.

It runs on every comment created, edited or deleted (`issue_comment`),
every push to a pull request and every formal review submitted, edited or
dismissed (through `.github/workflows/review-gate-relay.yml`, which
decides nothing: `pull_request` and `pull_request_review` run the pull
request's own copy, so the relay's completion runs the gate through
`workflow_run`; on a push its job `pending` also sets the new head
pending, bridge#303), and over every open pull request about every 15
minutes, best effort (`schedule`). All of them run the gate as the default
branch has it; it checks out nothing and runs no code of the pull request,
which makes that safe. The relay is a fast path; correctness rests on the
schedule. It uses no action, only the runner's `gh` and `python3`.

Known limits:

* Any workflow or token with `statuses: write` can post an
  `adversarial-review` status (the relay's job `pending` does, only
  pending), so a pull request that adds or changes a file in
  `.github/workflows` could forge one. Such a pull request is a process
  change, and its review must check exactly this: that no workflow it
  adds or changes can post the status or widen its permissions to do so,
  and that the gate and its relay stay as they are.
* A commit status belongs to a commit, not to a pull request: two pull
  requests with the same head commit share one `adversarial-review`
  status, set by whichever ran last.
* A pull request can change or delete its own copy of the relay, a
  fork's runs can wait for "Approve and run", and a fork's or
  Dependabot's token is read-only: a review's or push's effect then
  waits for the next comment or scheduled run.
* The schedule is about every 15 minutes, best effort: GitHub delays
  scheduled runs under load and sometimes drops them, and turns a public
  repository's schedules off after 60 days without activity; they stay
  off until someone enables the workflow again (Actions → review-gate →
  Enable workflow). A scheduled run and an event's run are not in one
  concurrency group, so a scheduled run that read the comments just
  before a new review can post after that review's own run, until the
  next run.
* A review attempt is seen only by its first three non-blank lines, and
  only its one Verdict line is judged: a header further down, or prose
  that contradicts the exact approved line, is not caught. Each needs a
  careless or bad-faith review that still writes the exact approved
  line.
* If every lookup of the head fails on a comment event, nothing can be
  marked; the next scheduled run decides.
* The gate checks the comment's form and its author's association, not
  which agent or person wrote it: under one account, the authoring
  agent could post a perfectly formed approval itself; and a header misspelt by more than two
  letters is not seen as an attempt.
* Deleting the newest review makes the one before it the newest again.
  So does editing a formal review: the API gives a formal review no edit
  time, so an edit is not detected, and a trusted reviewer who edits a
  blocking formal review so that it is no longer a review attempt makes
  the older approval the newest again.
* Dismissing a "Request changes" review ends the standing request, but
  not the review attempt its text is: while it is the newest attempt,
  the gate stays pending, and a new review comment is still needed.
* Line comments on the diff are not read: a review posted only as a
  line comment does not block.
* An organization member whose membership is private may show as
  CONTRIBUTOR to the workflow's token, so their reviews do not count:
  the gate's log shows the association it saw. Make the membership
  public, or add them as a collaborator.

`adversarial-review` must be made a required status check of `main` by
a repository admin (Settings → Branches → the rule for `main` →
Require status checks to pass before merging → add
`adversarial-review`); until then the gate only reports. The pull
request template (`.github/pull_request_template.md`) asks the author
the same questions; the reviewer checks the answers, not just their
presence.
