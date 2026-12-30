# Nearby social app | Codex master build document

**Edition 1.0 · 30 December 2026 · Implementation brief for a private pilot**

Build a mobile app where people who choose to be visible can find one another within about **500 metres**, post Stories and start a private conversation by mutual agreement. Becoming friends is a separate decision. People may voluntarily exchange social handles in chat. The first release has no premium subscription.

The product decisions come from `Nearby_App_Requirements.md` revision 2 and the product discussion. Everything needed to start is included here. The app name, branding and engineering defaults remain adjustable. This document describes work to implement. It makes no claim that the app has been built, tested or approved for distribution.

**Quick navigation.** Start with sections 1–2. Use sections 3–6 for screens and product rules, 7–9 for implementation and safety, 10–11 for the phases and checks, and 12–13 for setup and references.

## 1. Start here

Place this file in the project root. When using the starter bundle, also read `AGENTS.md` and `BUILD_STATUS.md`. If using this file alone, create a short progress log when starting. For a new repo, keep application code under `mobile/` and local backend assets under `supabase/`. Preserve existing conventions in an established repo.

### First prompt to give Codex

```text
Read Nearby_App_Codex_Master.md in full and follow the applicable repository instructions.
Inspect this project only. Check existing files and tool versions before changing anything.
Start at P0 in section 10 and implement through P2, including working code and tests.
If a verified phase already exists, preserve it and work on the first missing requirement.
Use the documented defaults for reversible choices. Use local services and synthetic data.
Continue with independent work if a dependency is missing. Do not fake a passing result.
Keep BUILD_STATUS.md current. End with the changed files, actual checks, open risks,
how I can run this build and the next precise task. Do not deploy or spend money.
```

### Continue prompt

```text
Read Nearby_App_Codex_Master.md and BUILD_STATUS.md. Check the working tree and verify
the last checkpoint. Implement the next incomplete phase in section 10 end to end.
Run its tests and relevant regressions, update the progress log and report the evidence.
Do not rebuild completed work. Keep the private pilot local unless I ask otherwise.
```

### Full build prompt

Use this instead of the staged prompts when you want Codex to keep going through all available phases.

```text
Use Nearby_App_Codex_Master.md and the current BUILD_STATUS.md. Work from the first
unverified task through P7. Complete each available implementation, test it and record
progress before moving on. Continue with independent tasks around blocked services.
Preserve prior user changes. Stay local and use synthetic data. Do not publish, link a
remote database or pay for services. Report any untested device behavior separately.
```

### Working agreement

- Use the latest explicit owner decision when a product choice changes. Record what changed and update affected tests. Keep unrelated projects, credentials and data out of this project.
- Inspect files and local changes first. Preserve user edits, migration history, platform identifiers and existing tooling. Never scaffold over an existing application. Avoid broad rewrites.
- Show a short plan, then implement. Key milestones should produce a demonstrable behavior, a negative test and a reproducible check. Do not stop after mockups or a list of things to build.
- Use an isolated local backend with test accounts. Keep a blocked integration visible in the log. Continue on contracts, tests and other independent work. Do not replace a blocked real service with a fake in a production build.
- Keep secrets out of files, screenshots, logs and chat. Do not link a remote project, reset shared data, publish, sign a store build, send real messages or buy services as part of this brief.

## 2. Product decisions and scope

### 2.1 Confirmed requirements

| ID | Requirement | What a user must experience |
| --- | --- | --- |
| R01 | Nearby discovery | See participating app users within about 500 m who meet the visibility rules. Never collect identities from nearby devices or outside social networks. |
| R02 | Location required for entry | During the private pilot, a person who declines location stays on setup. No Skip route to the main app, including Stories and existing chats. Recheck on return. |
| R03 | Automatic refresh | When foreground permission is still valid and phone location is on, resume and refresh without prompting again. If location is off, ask the user to enable it. |
| R04 | Independent visibility | Offer temporary visibility and Invisible Mode. Permission alone never publishes a profile or exact position. |
| R05 | Chat by consent | A request must be accepted before private messages can be exchanged. Users can keep talking in this app. |
| R06 | Friendship | A conversation and a confirmed friendship are different states. A conversation alone never grants friend privileges. |
| R07 | Stories | People can post Stories. Honor the author's selected audience on every view, reply and media request. |
| R08 | Story screenshots | Only a currently confirmed friend may screenshot someone else's Story. Restrict strangers, pending requests, chat-only contacts and former friends. See section 6 for device limits. |
| R09 | Voluntary social exchange | Omit dedicated Instagram and Facebook sharing, imported IDs and social profile buttons. People may type handles or links in accepted chats. |
| R10 | No launch subscription | No premium tier, subscription billing, paywall, paid badge or upgrade prompt in the initial release. Any later subscription is a separate decision. |

### 2.2 Recommended implementation defaults

Use these defaults to get a working build without waiting for minor choices. Keep them in named settings and tests. These engineering choices are provisional.

| Area | Default for the pilot | Reason |
| --- | --- | --- |
| Platform | Flutter and Dart, Android first. Keep the iOS interface compatible. Use a neutral working title, **Nearby**. | Exercise the Android capture controls on a real device first. |
| Server | Supabase Auth, Postgres with PostGIS, private Storage and private Realtime. Start locally. | One backend for account, distance, media and messaging checks. |
| Audience | Small, invited adult pilot. Use synthetic accounts for development. No random pairing. | Test consent and reporting in a limited setting. Confirm age rules before public rollout. |
| Account | Verified email and password, recovery, sign-out and account deletion. Display name required. Avatar, interests and short bio optional. | Avoid requiring phone contacts or social login. |
| Discovery | Fixed 500 m for version 1. Start hidden. Offer 15, 30 or 60 minutes. Both users opt in to appear to each other. | Avoid surprise exposure and repeated fine-grained radius searches. |
| Stories | Friends or Nearby per post, Friends preselected. Text, photo and short video. Expire after 24 hours. | Separate existing friendships from local discovery. |
| Messages | One-to-one text and in-app request notifications. Friends may be added after chat acceptance. | Complete one reliable, consent-based conversation before adding calls or groups. |
| Language | Plain English UI, Unicode input and translation-ready strings. Test Bangla names and messages. | Keep the pilot readable on Android phones. |

**Keep out of the first build.** Automatic Facebook lookups, imported address books, exact map pins, continuous background tracking, paid promotion, ad SDKs, gifts, AI matching, anonymous chat, group calls and payments. Sponsorships and optional purchases are ideas to evaluate separately. Do not add dormant billing or tracking dependencies.

### 2.3 Example of success

Mina and Rafi are test users 320 m apart. Both choose **Visible for 30 minutes**. Mina posts a Nearby Story asking who wants to play badminton. Rafi taps **Request chat**. Mina sees a request, with no unsolicited message. After she accepts they can talk, but Rafi still has no friend privileges. Mina sends a friend request. Rafi accepts. He can now take a standard screenshot of her Story where the platform supports this rule. If either unfriends, non-friend restrictions return. When visibility expires the Nearby Story leaves discovery, and their accepted chat persists. Entering the app still requires the pilot location check.

## 3. Screens and interactions

Design for a phone first. Use a five-tab home shell with one obvious primary action per screen. Adopt the existing design system if present. Otherwise use high-contrast text, restrained teal accents, clear labels and simple cards. No map of people's positions.

| Surface | Main actions | Empty, loading or failure behavior |
| --- | --- | --- |
| Welcome and location setup | Explain why location helps. Offer **Allow location** or **Open settings**. Keep privacy, help and account controls accessible. | Show one reason and a manual retry. Do not loop the system prompt. |
| Account and profile setup | Register, verify, recover access, accept guidelines, set a name and choose visibility. | Preserve unsent profile edits on a recoverable error. Never expose the registered email. |
| Home | Show Friends and Nearby Stories in separate sections. Show **Your Story** and the visibility timer. | If hidden, explain how to join Nearby. Friends content still follows its own audience rule. |
| Nearby | Show eligible profile cards with an avatar or initials, name, shared interests and a broad nearby label. Open a profile, request chat, block or report. | Show different messages for hidden, no matches, weak signal, offline and service failure. No fabricated users. |
| Create | Choose text, a photo or a short video. Preview, select audience, post, retry or discard. | Keep the audience visible. Never silently widen it. Show upload progress and an accessible error. |
| Story viewer | Navigate, pause, reply or request chat. Report or block. The author can delete. | Protect media before the first frame. If access ends, hide content and advance safely. |
| Messages | Separate Requests from Chats. Accept, decline, cancel or block. Show retries for unsent messages. | A pending request has no message composer. A double tap must never duplicate a send. |
| Profile and settings | Edit profile, manage friends and requests, stop visibility, inspect blocked users, get support, sign out or delete the account. | Explain the effect of unfriend, block and deletion. Require confirmation for destructive changes. |

Keep primary actions reachable with large text and a keyboard open. Use screen-reader labels, generous touch areas and focus order. Pair each status color with words. Test a narrow phone, large text, Bangla text, a slow connection and dark appearance if supported. Do not show contact details in previews or push notifications.

## 4. Location, visibility and nearby search

### 4.1 Entry and lifecycle

Check the device before displaying private screens. Resolve account state and onboarding before the home shell. A saved route, back button, notification or deep link must pass the same checks.

| Condition, in priority order | Behavior |
| --- | --- |
| Session ended, suspended or deleting | Clear sensitive state and stop presence. Show the appropriate account or support screen. |
| Permission has not yet been requested | Show the explanation first. Ask for foreground access only after the user taps. |
| Denied, restricted or no longer granted | Stay on setup. Offer manual retry if available or app settings otherwise. Never prompt repeatedly on launch. |
| Permission granted, phone location switched off | Stay on setup. Offer the operating system's settings action. Check again on resume. Never silently toggle it. |
| Both checks pass | Continue to sign-in, unfinished onboarding or the home shell. Refresh location locally without a new prompt. Start hidden unless a previously chosen session is still valid. |
| Both checks pass, but no sufficiently accurate fix | Show an accuracy or retry message for Nearby. Do not query with a stale or default point. Friends content and accepted chats remain available after the two entry checks. |
| App leaves foreground or permission is lost | Obscure sensitive screens. Stop location collection, end server presence when reachable and clear nearby results. Recheck on resume. Permission loss or location off returns to setup. |

If a permission was granted just once, recheck it when returning. Use app-specific permission text on both platforms. A temporary OS dialog should not start a second prompt. Never request access to location in the background.

**Suggested permission copy**

> Nearby uses your location while the app is open to find people within about 500 metres. You choose when others can see your profile. We never show them your exact position.

The entry screen is an app behavior. A server cannot trust a client assertion that a particular phone setting is enabled. Enforce identity, time, visibility, membership, audience and block rules independently on the server.

### 4.2 Visibility and data lifetime

1. The default is **Invisible**. A hidden user can use eligible Friends Stories and existing chats after entry checks. Do not upload a location while hidden. A location refresh for a hidden user stays on the device.
2. Choosing a duration records an absolute server expiry. Show **Visible for 24 more minutes** and a one-tap **Go invisible**. Refreshing a position never extends the user's chosen duration.
3. While visible and in the foreground, use a fresh, accurate fix. Suggested initial bounds are a fix at most 30 seconds old and reported accuracy of 100 m or better. Reject invalid coordinates, impossible times and stale samples. Explain when approximate location is too broad for 500 m.
4. Start with an update about every 30 seconds while visible, tuned for accuracy and battery. Require a server-received sample younger than 90 seconds. A stalled device becomes ineligible at 90 seconds even if cleanup is delayed. Never replay offline location updates.
5. On background, remove the current point promptly when online. Preserve only the unexpired visibility choice for a possible return. A new accurate foreground reading is required before reappearing. A reconnect cannot restart an expired or cancelled session.
6. **Go invisible**, sign-out and account deletion cancel visibility. Use a session identifier and increasing update sequence to reject late writes. If offline, clear locally, show that removal is pending and retry cancellation before further updates. Other clients age out by the freshness limit.
7. Store at most one current point per user. Replace it in place, purge expired points promptly with a scheduled task and test the job. Do not retain location trails. Keep coordinates out of application logs, analytics, error reports, notifications and Realtime. Document backup retention separately.

### 4.3 Exact server decision

Use database time in UTC. A valid update is from the active foreground session and has a newer sequence than the last accepted event for that session. A pair can appear in Nearby only if **all** checks pass.

```text
visible(user, now) =
    account active AND session not cancelled AND now < visible_until
    AND foreground presence active AND 0 <= age_of_received_sample < 90 seconds
    AND sample passed freshness and accuracy checks

nearby(viewer, author, now) =
    viewer is authenticated AND viewer != author
    AND visible(viewer, now) AND visible(author, now)
    AND no block in either direction
    AND ST_DWithin(viewer.point, author.point, 500)
```

Use `geography(Point,4326)` with a GiST spatial index. Construct points in longitude, latitude order. The geography predicate uses metres. Treat the mathematical 500 m boundary as inclusive, but show an approximate range because phone readings have measurement error.

- Derive the viewer from the verified session. Load the viewer's latest point on the server. Never accept a search centre, another viewer ID or a client-controlled radius in a list request.
- Return a minimal public profile and **Within about 500 m**. Avoid exact distance, bearings, nearest-first sorting, live movement, exact last-seen times, total counts and raw row objects. Use stable pagination with opaque cursors and a default limit of 20.
- Rate-limit refreshes and location changes. Handle suspicious jumps without revealing another user's position. Location is user-supplied and can be inaccurate or spoofed. Do not claim verified physical proximity.
- Recheck eligibility when opening a nearby profile, requesting a new chat, fetching a Nearby Story or loading its media. Do not trust an old list item. Cancel visible content on a change event or local timer and revalidate on resume.

## 5. Chat, friendship and blocking

Treat each pair of users as two independent relationships, plus a block in either direction that overrides both. Use a canonical pair key, ordering the two account IDs consistently, so reversed requests cannot create two relationships. A Story reply must follow the same consent checks as a chat request.

| Action | Server precondition | Atomic result |
| --- | --- | --- |
| Request chat | Both are eligible nearby users. No active chat, pending request, block or cooldown. | Create one pending request. Allow an optional Story reference after access checks. No free-form messages before acceptance. |
| Accept chat | Only the recipient, while pending, unexpired, both active and unblocked. | Create or return the single accepted conversation. Do not create a friendship. |
| Decline or cancel | Recipient declines or sender cancels. | Close the pending request. Suggested delay before a new attempt is 24 hours. No direct message access. |
| Send message | Authenticated participant, accepted conversation, both active, no block. | Persist once per client message ID. A retry returns the existing message. Server supplies order and time. |
| Request friendship | Accepted conversation, no friendship or pending friend request and no block. | Create one pending friend request. The recipient can accept or decline. The sender can cancel. |
| Accept friendship | Recipient accepts an active request. Both accounts remain eligible and unblocked. | Activate the friendship, refresh both views and recompute Story access and screenshot rules. |
| Unfriend | Either current friend. | End friendship and remove Friends-only access immediately. Keep accepted chat unless blocked. Reapply non-friend capture restrictions. |
| Block | Either user, from profile, Story, request or conversation. | Hide both profiles from one another, invalidate requests, end friendship, close chat access, stop delivery, remove cached media and prevent new interaction. |
| Unblock | Only the person who set that block. | Remove that direction only. Do not recreate a chat, friendship or pending requests. Require fresh consent. |

By default a valid pending chat request lasts 24 hours and may be accepted after either person leaves the radius. Do not expose a last location or revive an expired Story. Eligibility at creation, then consent at acceptance, keeps discovery separate from continued conversation.

Use a transaction and pair lock for acceptance, blocking, unblocking and sending. Recheck both block directions inside the transaction. A racing acceptance or queued send must never revive a blocked relationship. After unblocking, a new chat gets a new conversation ID and cannot reopen prior history.

**Private messaging.** Start with plain text, up to 2,000 characters. Support Unicode, pagination, retry and reconnect. Store before notifying. Avoid automatic link previews. Open only validated web links after a deliberate tap. Users may exchange handles themselves. Never scrape, import or match contacts. Avoid claiming end-to-end encryption unless a reviewed implementation actually provides it.

## 6. Story audience and screenshot rules

### 6.1 Audience comes first

A Story has one author, one chosen audience and a server expiry of 24 hours from publication. The author may delete it early. A draft or failed upload is visible only to its owner. Hidden, expired, removed or deleted content cannot be retrieved from an old link. For a normal live Story, apply the following rules in order.

| Viewer | Friends Story | Nearby Story | Screenshot policy when viewable |
| --- | --- | --- | --- |
| Active author | Own view | Own view | Allow own capture |
| Blocked in either direction, suspended or signed out | Deny | Deny | No content |
| Confirmed friend | Allow | Require current Nearby eligibility | Allow |
| Stranger, pending request, accepted chat only or former friend | Deny | Require current Nearby eligibility | Restrict |
| Relationship unresolved | Wait for verification | Wait for verification | Protect before drawing |

The Story author must be active. If the author goes invisible or leaves discovery, hide that author's Nearby Stories from other people. Visibility may resume before Story expiry. A friend outside the radius can still see a Friends Story. Friendship never expands the selected audience of a Nearby Story.

**Reply behavior.** With a current accepted chat, send a reply through normal message checks. Without one, show **Request chat** only when eligible. Recheck the Story when referenced. After expiry, an existing reply can show **Story unavailable** without the original media or text.

### 6.2 Capture controls

- **Android.** Protect the Story window with `FLAG_SECURE` before drawing any restricted frame, including transitions, loading, thumbnails and app switcher previews. Prefer neutral placeholders outside the viewer. Clear protection only for verified friend or owner content when no other sensitive surface requires it. Reapply before moving to another author. Restore the previous secure state on exit.
- **iPhone.** The standard screenshot notification arrives after capture. It cannot undo the screenshot. Inform authors before sharing with Nearby that screenshots may still be possible. Hide previews in the app switcher and cover restricted content during detectable live capture where supported. No unsupported UI tricks or guarantees.
- **Both.** Close or cover content when access changes. Recheck on author change, resume, unfriend, block, expiry or lost authorization. A screenshot taken earlier cannot be recalled. External cameras cannot be controlled. Sending a screenshot alert to another person is a separate product decision.
- A screenshot restriction is a device safeguard. It never replaces backend authorization. Test with the phone's actual screenshot controls, including fast friend-to-stranger swipes.

### 6.3 Publishing media

Use private staging, random object names and server-side validation. Suggested limits are 500 characters for text, one photo up to 8 MB or one video up to 15 seconds and 25 MB. Show a clear validation message before transfer when possible.

Accept only supported formats. Verify bytes, duration and dimensions on the backend. Sanitize and re-encode with bounded resources, remove embedded location metadata and process thumbnails like originals. Keep files private until processing and safety checks finish. Offer retry and delete incomplete uploads. If the local media processor is missing, finish the text path and record the remaining photo or video tests as blocked. Never publish raw files to bypass processing.

Reauthorize every media read, including thumbnails and range requests. Use authenticated private reads with policies or a streaming handler that verifies the caller. Do not issue reusable public links. Use short in-memory caching only, clear it on access loss and purge expired objects through the Storage API. A read must fail at expiry even before physical cleanup.

## 7. Engineering plan

### 7.1 Code layout and boundaries

| Path for a new project | Responsibility |
| --- | --- |
| `mobile/lib/app/` | App bootstrap, theme, routing, dependencies and the location entry check. |
| `mobile/lib/core/` | Clock, errors, small UI components, safe logging and platform interfaces. |
| `mobile/lib/features/` | Separate folders for account, profile, discovery, chat, friends, Stories and safety. |
| `mobile/test/` and `mobile/integration_test/` | Fast domain and widget tests, plus end-to-end device flows. |
| `supabase/migrations/` | Ordered, reviewed SQL for schema, indexes, permissions, policies, functions and cleanup. |
| `supabase/functions/` | Server-only tasks such as media handling or account deletion when SQL alone is insufficient. |
| `supabase/tests/database/` | Database tests for identity, relationships, location, access, races and expiry. |
| `spec/` and `docs/` | Synthetic scenarios, privacy notes, setup, decisions, device checks and release checklist. |

Prefer a feature-oriented Flutter app. Widgets render state and dispatch actions. A controller or view model owns each screen's state. Repositories encapsulate data access. Platform adapters handle location, lifecycle and capture protection. Inject a clock and these adapters so tests can simulate expiry and platform transitions.

Keep one established state-management and routing approach. For a fresh project, consider Riverpod, go_router, supabase_flutter and geolocator after compatibility checks. Use an Android platform channel for secure-window changes if an existing supported package cannot handle transitions. Lock compatible versions and commit application lockfiles. Avoid parallel state systems or a dependency for each small helper.

### 7.2 Suggested data model

Use UUIDs for externally referenced objects, UTC timestamps and foreign keys. Use server-generated times, constraints, deletion policies and small, explicit response objects. Keep account secrets within Auth. Schema names below describe responsibilities and can be adapted to existing conventions.

| Entity | Essential fields and constraints |
| --- | --- |
| `profiles` and `account_state` | Auth user ID, display name, avatar reference, bio, interests. Separately store active status, terms version and acceptance time, deletion state and eligibility. Users cannot write protected status fields. |
| `visibility_sessions` | User, session ID, start, absolute end, cancelled time and last accepted sequence. One current session per account. Replacing a session invalidates its predecessor. |
| `current_locations` | Private table keyed by user, active session ID, geography point, reported accuracy, fix time and server receipt time. GiST index on point. Never expose or replicate this table to clients. |
| `chat_requests` and `friend_requests` | Sender, recipient, normalized pair, state, creation, optional expiry and response times. Reject self-pairs. Unique pending row per pair per type. Optional Story ID on a chat request. |
| `conversations` and `messages` | One open conversation per normalized pair. Message has conversation, sender, client ID, text, optional live Story reference, server order and time. Unique on conversation, sender and client ID. |
| `friendships` and `blocks` | One active friendship per normalized pair. Blocks are directional with a unique blocker and target pair. Never permit self-blocks. |
| `stories` and `media_assets` | Author, audience, type, text or verified asset, draft state, moderation state, publication, expiry and deletion. Assets carry owner, object key, processing state and validated media properties. |
| `reports` and `moderation_actions` | Reporter, authorized target, reason, state, timestamps and restricted action trail. Never share the reporter's identity with the reported user. |
| `deletion_jobs` and rate-limit records | Minimal retryable job state and short-lived counters. No coordinates, message bodies or plaintext secrets. |

Index inbox and request lists by participant and time, message pages by conversation and server order, and Stories by author, publication and expiry. Add indexes for both directions of block checks. Test the spatial query plan against a representative synthetic dataset. Avoid indexing every column without evidence.

### 7.3 Access control

**Row Level Security (RLS)** is a database rule that limits which records a caller can read or change. Test authorization with real low-privilege sessions as well as SQL tests. A hidden button cannot protect data.

- Use the public project URL and a publishable client key in the app. Put server secrets only in server-side secret storage. Keep ignored local configuration and a placeholder-only example. Avoid printing tokens or full requests.
- Keep sensitive tables in an unexposed schema. Deny direct location reads, global profile listing and arbitrary contact lookup. Expose only selected operations. Enable RLS on every exposed table, with explicit grants, ownership checks and write checks. Deny anonymous access to social data.
- Prefer invoker functions and narrow policies. If a privileged helper is essential, restrict it to an unexposed schema, use a minimal role, explicit caller checks, fixed search path with qualified names and explicit execute grants. Revoke default public execution. Test both the wrapper and underlying privileges.
- A server function validates the user's token and account status, derives identity, validates input and checks authorization on every request. Use a user-scoped client for ordinary operations. Confine administrative credentials to the smallest possible server-only operation. Never trust client-supplied roles, paid status, friendship, sender IDs or editable auth metadata.
- Private Storage must authorize object paths for upload and retrieval. Include ownership, audience, block, expiry and moderation checks. Deny directory listing to unrelated users. Never grant mobile clients moderator privileges.
- Use a private per-user Realtime channel for minimal invalidation signals. Subscribe only to the current user's channel, enforce authorization and let trusted server events trigger a fresh authorized read. Never broadcast coordinates, raw message bodies or Story media. Avoid treating a previously authorized subscription as permanent proof of access.
- On reconnect, recheck account and location, reconcile new events, refresh relationship state and deduplicate by ID. Discard requests tied to a previous account. Disable offline access to nearby lists and restricted Stories. Purge app caches and unsubscribe on sign-out.
- Limit data returned to moderators. A report may include only the specifically reported item and narrowly required context. Keep a separate audit trail without private conversation history or location data.

## 8. Operation contracts

These are logical interfaces. Map them to tested database functions or server handlers. Keep one source of truth for each rule. All writes authenticate the actor. Sensitive reads recheck authorization. Shared mutation retries must be safe.

| Operation | Input from client | Result or guard |
| --- | --- | --- |
| `save_profile` | Allowed name, avatar, bio and interests | Return the caller's sanitized profile. Reject unknown protected fields. |
| `start_visibility` | Allowed duration and request ID | Return session ID and server end time. No listing until a valid sample arrives. |
| `update_presence` | Session ID, sequence, fix time, accuracy and point | Return receipt and freshness deadline only to the owner. Reject superseded sessions and out-of-order samples. |
| `pause_presence` / `end_visibility` | Current session ID and sequence | Pause removes the point. End also cancels the timer. Old events cannot cancel a different session. |
| `list_nearby` | Optional opaque cursor | Apply section 4.3. Return minimal cards and next cursor. Do not accept a centre, target or arbitrary radius. |
| `get_profile_card` | User ID from an authorized context | Require current nearby eligibility or a valid request, friendship or conversation. Apply minimal identity fields only. |
| `request_chat` / `respond_chat` | Target and optional Story ID, or request ID and action | Check current eligibility at creation. Only an authorized transition may return an accepted chat ID. |
| `list_inbox` / `list_messages` | Cursor and conversation ID where relevant | Return only the caller's requests, accepted conversations or authorized page of messages. |
| `send_message` | Conversation ID, client message ID, text, optional Story reference | Return the committed message or the same prior result on retry, subject to current access. |
| `request_friend` / `respond_friend` / `unfriend` | Target or request ID and action | Change only the authorized pair. Notify both clients to refresh permissions. |
| `create_draft` / `publish_story` / `delete_story` | Type, audience and content or owned asset ID | Verify owner and media status. Fix server expiry on first publication. Retrying never extends it. |
| `list_stories` / `open_story` / `read_media` | Audience and cursor, Story ID or asset ID | Recheck access per object. Return an expiry and current relationship state for the viewer. |
| `block_user` / `unblock_user` | Target ID | Apply immediate, directional changes in section 5. Return a generic result. |
| `report_item` | Authorized target type and ID, reason, limited comment | Return a receipt. Never disclose internal investigation details. |
| `request_account_deletion` | Recent authentication and clear confirmation | Disable access, cancel presence, revoke sessions and queue an auditable deletion job. |

Use stable client-facing errors for unavailable content, expired presence, permission needed, invalid input, rate limits and temporary failure. Avoid leaking whether a stranger exists, blocked the viewer or moved away. Paginate bounded results. Make the server the authority for expiry, identity and concurrency.

### Suggested initial abuse limits

Start with five new chat requests per account per hour, one pending request per pair, a 24-hour retry delay after decline, 30 messages per minute per account and bounded media uploads. Tune from pilot observations. Enforce limits server-side and explain retry times. Keep safety actions such as blocking available during a messaging cooldown.

## 9. Privacy, safety and distribution

### Required pilot safeguards

1. Explain location use, audience, retention, screenshot limits and how to leave discovery. Log consent version and time without retaining a movement history. Keep precise location out of analytics, support exports and promotions.
2. Publish community rules and require agreement before posting. Provide accessible block and report controls on profiles, Stories, chat requests and messages. Limit abusive content through validation, moderation checks and human review.
3. Include a restricted report queue with review, remove, suspend, resolve and audit actions. Provision staff roles securely. Avoid a client-side admin switch. Give testers a working support path and define who handles urgent reports.
4. Make account deletion available from settings and through an accessible help route even if location is denied. Require a secure identity check. Hide the account immediately, revoke sessions, stop delivery, purge media and delete or anonymize affected records. Test failed-job retries. Define any mandatory retention exceptions and backup handling before using real data.
5. Never use real contacts, real private conversations or production coordinates in tests. Start with fictional profiles. Log error categories and timing rather than sensitive payloads.

### Release decisions that remain open

| Decision | Pilot treatment | Before publishing |
| --- | --- | --- |
| Mandatory location | Keep the requested strict entry check in the private pilot. | Apple's review rules restrict conditioning app use on Location Services. Google Play expects reasonable alternatives when sensitive permissions are denied. Review an alternative that preserves existing chats and settings while pausing Nearby. This needs an owner decision. |
| iPhone screenshot protection | Keep the relationship rule and show honest limitations. | Test actual iPhones. Decide whether non-friend Stories are suitable for the iOS release if full capture prevention is essential. |
| Audience and moderation | Use a limited adult pilot as a provisional default. | Confirm audience, age assurance, content filtering, complaint handling, safety contact, response process and public policies. Review Google Play child-safety obligations for social apps even if adults are the intended users. |
| Privacy and deletion | Use test data and implement deletion paths. | Publish accurate privacy, deletion and support pages, confirm real retention periods, review relevant laws and complete store disclosures. |
| Costs and revenue | No subscription or billing code. Track media usage and local performance. | Price storage, delivery, moderation and operations. Consider clearly labelled sponsored Stories only after separate approval. No sale of personal location or private conversations. |

Do not silently switch the pilot to a relaxed location policy or promise store acceptance. Never show reviewers a different experience from end users. Keep public release separate from completing a local build.

## 10. Implementation sequence

Work in the order below. Choose the smallest usable change for each step. Finish each slice across UI, server, access controls and tests. Read section 11 for the expected evidence. A later phase can proceed around a documented tooling gap, but cannot turn an unverified dependency into a pass.

| Phase | Deliverables | Exit check |
| --- | --- | --- |
| P0 · Inspect and scaffold | Inventory repo, working tree, Flutter and Dart, Android SDK, emulator, Docker and Supabase CLI. Create missing skeletons safely. Document local setup, ignore secrets, add configuration examples, test bootstrap and a reproducible check script. | A fresh checkout has a documented path to a running shell. Record missing tools explicitly. T01–T02. |
| P1 · Entry and accounts | Implement the location state machine, route guards, foreground lifecycle, auth and recovery, profile, terms, eligibility and sign-out. Add account and profile migrations and policy tests. | Denial, settings return, revocation and session restoration work without route leaks. T03–T08. |
| P2 · Nearby | Add PostGIS and private location migrations, visibility timer, invisible mode, pause/cancel, cleanup, safe list cards, basic block checks, refresh limits and two-device seed flow. | Two visible accounts appear within range. Hidden, stale and out-of-range users disappear. Raw coordinates are inaccessible. T09–T14. |
| P3 · Conversations and friends | Add requests, pair uniqueness, accepted text chats, message retries, private refresh events, friend states, block/unblock and reconnect. | Two people request, accept, chat and separately become friends. A third account cannot read the conversation. T15–T21. |
| P4 · Stories and capture | Build text Stories, audience controls, expiry, replies, screenshot adapter, first-frame protection and access revocation. | A chat-only viewer and confirmed friend get distinct policies on the same eligible Story. T22–T27. |
| P5 · Private media | Add photo and short-video pipelines, protected previews, server validation, safe streaming, retries and cleanup. Apply the same privacy checks to avatars and previews where relevant. | A copied media path cannot bypass audience checks. Bad uploads fail safely. T28–T30. |
| P6 · Safety and deletion | Finish reporting, moderation work queue, action audit, terms/help, throttling, deletion jobs, staff checks and data cleanup. | Synthetic reports can be resolved and a test account removed. No real participants before the safeguards work. T31–T34. |
| P7 · Pilot verification | Rebuild locally, run full checks, exercise physical devices, review privacy and performance, document limitations, prepare a debug build and operator instructions. | Classify the build as ready for a controlled pilot or list blockers. No app-store upload. T35–T38 and all prior checks. |

**First handoff target.** Through P2, the owner should be able to sign in to two local test accounts, see both start hidden, enable visibility, find the other account and watch it disappear when hidden. Provide the precise steps, local configuration and evidence. Use synthetic accounts for this development demo.

## 11. Acceptance tests

Each ID is a test obligation. Separate automated tests from physical-device observations. Record test names and commands. A single UI screenshot cannot establish a backend access rule.

### P0 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T01 | Setup | Start an isolated checkout with documented prerequisites. | The app shell boots with local configuration. Missing configuration gives a safe setup message. No secret or production endpoint is committed. |
| T02 | Database | Rebuild on an empty disposable local database and apply every migration. | Schema, extensions, private buckets, permissions and test fixtures are reproducible without dashboard edits. |

### P1 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T03 | Device | Deny the first prompt, reopen and try back navigation, a chat link and a Story link. | Setup stays in control. No private screen flashes, no Skip action and no repeated system prompt. |
| T04 | Device | Allow foreground location, then reopen with services on. | Location refreshes without a redundant prompt. A new account stays hidden. |
| T05 | Device | Disable phone location, return from settings, then revoke permission or let one-time permission lapse. | Every state is rechecked. No silent switch-on. The appropriate settings or retry action is shown. |
| T06 | Widget | Grant only approximate access or simulate a timeout, stale fix or poor accuracy. | No default or old coordinates are used. Nearby offers retry. A valid permission and enabled services still satisfy the entry check. |
| T07 | Integration | Register, verify, recover, edit a profile, sign out and switch accounts. | The new session cannot see old cached content. Another account cannot alter the profile or assign moderation rights. |
| T08 | Database | Attempt to access protected social data without an active, eligible account. | Anonymous, suspended and deletion-pending sessions cannot retrieve or publish social data. |

### P2 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T09 | Database | Place eligible users at 499 m, 500 m and 501 m with a controlled clock. | The inclusive rule returns the first two only. Verify constructed geodesic distances independently and account for floating-point rounding in the fixture. |
| T10 | Database | Try self, hidden viewer, hidden author, block in either direction, expired session and 90-second-old presence. | The affected pair never appears. Test the server decision before the cleanup job runs. |
| T11 | Integration | Attempt a raw location read, arbitrary centre or radius, spoofed viewer or bulk profile listing with a test session. | Each is rejected. Authorized results, streams and logs reveal no coordinates, bearings, exact distances or location history. |
| T12 | Device | Choose 15, 30 and 60 minutes with a controlled clock. Refresh, background, resume and go invisible. | Refresh cannot extend the timer. Background stops updates. Resume needs a fresh fix. Manual cancellation persists. |
| T13 | Integration | Disconnect while visible, kill the app and replay delayed presence after cancellation or a newer session. | An unreachable user ages out by 90 seconds. Old updates cannot restore visibility or cancel a newer session. |
| T14 | Integration | Use two local accounts, then stop visibility or move one beyond range. | Both can discover one another only with valid mutual visibility. Empty, offline and inaccurate-location screens are distinct. |

### P3 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T15 | Database | Try self-requests, simultaneous reversed requests, sender acceptance and direct sends before acceptance. | No self-pair or duplicate pending pair. Only the recipient can accept. No private message is delivered early. |
| T16 | Integration | Decline, cancel and expire separate requests. Try immediate repeat and acceptance after expiry. | The closed request cannot open chat. Cooldown is enforced. No automatic friendship. |
| T17 | Integration | Accept once, lose proximity, retry a send with the same client ID, then reconnect on both devices. | One accepted conversation persists. Each message appears once in server order. Reconnect fills missed events. |
| T18 | Integration | Use a third test account to open another conversation or subscribe to another inbox. | Cross-account reads, writes and subscriptions fail. Invalidations contain no private payloads. |
| T19 | Database | Accept a chat, send a friend request, accept it, then unfriend. | Chat-only and pending are non-friends. Only confirmation activates friendship. Unfriending removes privileges while preserving accepted chat. |
| T20 | Integration | Race a block against an acceptance or send. Exercise both block directions and unblock one side. | Neither party can access the other’s content after a block. Unblocking restores no prior relationship. The remaining block still wins. |
| T21 | Widget | Send a handle or link in an accepted chat and inspect the profile and sharing UI. | Voluntary text works. No social import, external account lookup, automatic link preview or dedicated Facebook or Instagram buttons. |

### P4 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T22 | Database | Compare a nearby stranger, nearby friend and distant friend for both audiences. | Only current friends see Friends Stories. Nearby Stories require current proximity even for friends. Blocking wins. |
| T23 | Integration | At 24 hours, after deletion, after hiding or during a moderation removal, open a cached reference. | Expired, deleted or removed content cannot be retrieved. Hiding removes Nearby access. Previous text replies do not restore the original Story. |
| T24 | Widget | Reply as a stranger, then as an accepted chat partner. | The first action creates a request only. After acceptance the reply is sent to the existing chat. |
| T25 | Android phone | Capture the same eligible Story as stranger, pending friend, chat-only contact, confirmed friend, then former friend. | Standard screenshots are restricted except during confirmed friendship. Test and record the actual phone and OS. |
| T26 | Android phone | Switch rapidly from friend to stranger, lose friendship while viewing, background the app and exit the viewer. | Protected transitions and previews expose no unsafe frame. On exit the previous secure-window state is restored. |
| T27 | iPhone | Test a non-friend Story, system screenshot and live capture on a real iPhone when available. | Authors see truthful limits before sharing. Record actual platform behavior. Leave untested iOS work marked unverified. |

### P5 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T28 | Integration | Upload a valid photo and video, plus malformed, oversized, long, wrong-type and location-tagged files. | Only validated, sanitized outputs can become visible. No location metadata. Interrupted uploads can be retried or discarded. |
| T29 | Integration | Copy an asset path or thumbnail, switch accounts, block or expire the Story, then request a new byte range. | Unauthorized reads and listing fail. A previously valid reference cannot fetch more protected content after access ends. |
| T30 | Database | Advance time before and after cleanup. Retry processing and purge jobs. | Only one Story is published. Reads stop at expiry. Orphaned files and expired location rows are removed without affecting live objects. |

### P6 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T31 | Integration | Report content and block the author. Review as an authorized moderator and as an ordinary user. | A report reaches the restricted queue. The moderator can act and record an audit event. A normal user cannot read reports or become staff. |
| T32 | Integration | Exceed request and message limits, then try to block someone. | Abusive sends are limited by the backend. A useful retry state appears. Blocking still works. |
| T33 | Integration | Request deletion with location denied, retry an interrupted job and try an old session. | Help and secure deletion remain reachable. No new reads or sends. Personal media and account data follow the documented deletion policy. |
| T34 | Review | Inspect configuration, logs, telemetry, fixtures, private storage rules and notification previews. | No credentials, raw GPS points, private message bodies or public user-media buckets are exposed. All staff-only operations are restricted. |

### P7 checks

| ID | Test level | Action | Expected result |
| --- | --- | --- | --- |
| T35 | Device | Run the complete two-device walkthrough using large text, Bangla input, a narrow screen, loss of network and app restart. | No overflow, duplicate sends, unexpected publication or stale confidential content. Core actions work with accessibility labels. |
| T36 | Review | Inspect the release candidate for pricing and third-party integrations. | No subscription, upgrade prompt, advertising SDK, paid feature, social lookup or background location permission is present. |
| T37 | Performance | Measure list latency and query plan with a documented synthetic dataset. Profile a Story session, network transfer and location frequency. | Record environment, sample size, timings, resource use and issues. No unbounded query, uncontrolled upload or background polling. |
| T38 | Build | Run a clean build and regression suite. Compare test evidence against each requirement. | Provide a verified local artifact if possible, exact commands, device matrix, outstanding failures and public-release decisions. No invented pass. |

### Requirement coverage

| Product rule | Primary checks |
| --- | --- |
| R01 · Nearby participants only | T09, T10, T11, T14, T21 |
| R02 · Required entry check | T03, T05, T06, T33 |
| R03 · Automatic refresh | T04, T05, T12 |
| R04 · Visibility and privacy | T10, T11, T12, T13, T14, T34 |
| R05 · Accepted chats | T15, T16, T17, T18, T20, T24 |
| R06 · Separate friendship | T19, T20, T25 |
| R07 · Stories and audience | T22, T23, T24, T28, T29, T30 |
| R08 · Screenshot policy | T25, T26, T27 |
| R09 · Voluntary social exchange | T21, T36 |
| R10 · Subscription-free launch | T36 |

## 12. Local build, test and handoff

### Setup and commands

Check the installed versions and help before choosing flags. Run project scripts where they already exist. These examples assume a new layout. Do not run a command in a directory that does not yet exist.

```sh
# Project root, when Git is initialized
git status --short

# Inspect the development tools
flutter --version
dart --version
flutter doctor -v
flutter devices
docker version
supabase --version
supabase --help
supabase test db --help

# Project root, after local configuration and migrations exist
supabase start
supabase test db

# Flutter app directory
cd mobile
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

- With no existing Flutter app, check `flutter create --help`, generate in the empty `mobile/` directory and retain repository instructions. For a fresh Supabase setup, check `supabase init --help` and initialize locally only when configuration is absent. Check local command help for creating migrations. Review SQL and replay on a clean, disposable database before marking a database change done. Never reset a shared environment.
- Provide an example configuration with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` placeholders. Document how to obtain the local **publishable** value, load it safely and reach the local backend from each emulator or phone. A phone's loopback points to that phone. Avoid global cleartext exceptions or opening a database to the internet.
- Document the exact run command for this repository. For a fresh Flutter project using an ignored settings file in `mobile/`, a suitable pattern is `flutter run --dart-define-from-file=local.json`. Include the same configuration when it is required for device tests and the local debug build. Never include server keys in a mobile build.
- Once integration tests exist, format them too and run `flutter test integration_test` with a configured target. Run `flutter build apk --debug` with the appropriate test configuration when Android tooling is available. Verify the output path and install on a test device before claiming a successful device run. Record iOS checks separately on suitable hardware.
- Add repository-specific commands to set up synthetic users, smoke-test server functions, execute database and API tests, verify media cleanup and run any worker tests. Add a repeatable local or CI check for formatting, static analysis, unit tests, widget tests and database policies. Never use live data for CI.
- The optional starter folder contains `spec/acceptance.csv` and `spec/rule_cases.json`. Use the CSV as a test index. The JSON supplies 54 synthetic examples covering entry, proximity, consent and Story permissions. Turn them into assertions against the real implementation. Keep these files consistent with product changes. Standalone users can derive the same cases from sections 4–6 and 11.

### Two-device pilot walkthrough

1. Use two isolated test sessions, Mina and Rafi, plus a third account, Tuli, for negative tests. Use controlled simulator positions or test-only adapters. Keep test controls out of release builds.
2. Deny location on one device. Try a saved chat route, then grant access through settings. Open again. Check that no duplicate prompt occurs and the account is still hidden.
3. Set both test positions 320 m apart and enable visibility. Verify reciprocal discovery, hide one participant, restore visibility, move beyond 500 m and return. Verify that card responses contain no raw coordinate fields.
4. Post a Nearby Story, request chat, accept it, send one message and retry its client ID. Verify a single saved message. Confirm that Tuli has no conversation access.
5. Check Story screenshot behavior before and after separate friend acceptance. While still friends, move apart by more than 500 m and verify that a Friends Story remains available. Move back, open a Nearby Story and unfriend while the viewer is open. Confirm protection returns on supported devices.
6. Expire a Story, disconnect from the network, reconnect, block a user and try a saved media reference. Check that every expired or unauthorized read fails. Verify the report queue and remove test accounts.

### Definition of done

A phase is verified when its user flow works, unauthorized paths are tested, changes are reproducible, and the evidence is in `BUILD_STATUS.md`. Distinguish **implemented**, **verified**, **blocked** and **not run**. A mock can prove a UI state. Real database permissions, screenshot behavior and device routing require their own evidence.

At each handoff record the phase, files changed, migrations, test IDs, actual commands with results, device and OS, outstanding decisions, any failing checks and the next task. Provide beginner-friendly run instructions. If an action needs an external credential or device, name the precise gap without collecting secrets. A successful debug build alone does not establish store readiness.

## 13. Official references for implementation

Reviewed for this brief on 30 December 2026. Check the installed versions and current rules again before implementation and public release. These sources explain platform constraints. Product defaults such as the 90-second timer are design choices.

| Topic | Reference |
| --- | --- |
| Repository instructions | [Codex project instructions](https://developers.openai.com/codex/guides/agents-md/) |
| Flutter implementation | [Architecture](https://docs.flutter.dev/app-architecture/guide) · [Flutter CLI](https://docs.flutter.dev/reference/flutter-cli) · [Integration tests](https://docs.flutter.dev/testing/integration-tests) |
| Location behavior | [Android foreground permissions](https://developer.android.com/develop/sensors-and-location/location/permissions) · [Android location settings](https://developer.android.com/develop/sensors-and-location/location/change-location-settings) · [Apple Location Services](https://support.apple.com/en-us/102647) |
| Capture limits | [Android secure windows](https://developer.android.com/security/fraud-prevention/activities) · [Apple screenshot notification](https://developer.apple.com/documentation/uikit/uiapplication/userdidtakescreenshotnotification) |
| Distance query | [PostGIS ST_DWithin](https://postgis.net/docs/ST_DWithin.html) · [Supabase geographic data](https://supabase.com/docs/guides/database/extensions/postgis) |
| Supabase access | [API security](https://supabase.com/docs/guides/api/securing-your-api) · [Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security) · [Server functions](https://supabase.com/docs/guides/functions/auth) |
| Private data and testing | [Storage](https://supabase.com/docs/guides/storage/buckets/fundamentals) · [Realtime authorization](https://supabase.com/docs/guides/realtime/authorization) · [Local migrations](https://supabase.com/docs/guides/local-development/database-migrations) · [Database testing](https://supabase.com/docs/guides/database/testing) |
| Apple distribution | [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · See sections 1.2, 5.1.1, 5.1.2 and 5.1.5. |
| Google Play distribution | [Sensitive permissions](https://support.google.com/googleplay/android-developer/answer/9888170?hl=en) · [User content](https://support.google.com/googleplay/android-developer/answer/9876937?hl=en) · [Child safety](https://support.google.com/googleplay/android-developer/answer/14747720?hl=en) · [Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en) |
