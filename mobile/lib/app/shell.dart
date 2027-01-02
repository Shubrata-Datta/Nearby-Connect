import 'package:material_ui/material_ui.dart';

import '../core/appearance.dart';
import '../core/design.dart';
import '../features/discovery/discovery_view.dart';
import '../features/chat/chat_view.dart';
import '../features/friends/friends_view.dart';
import '../features/stories/story_view.dart';
import '../features/profile/profile_view.dart';
import '../features/safety/safety_view.dart';
import 'controller.dart';

class HomeShell extends StatefulWidget {
  const HomeShell(this.c, {super.key, this.appearance});
  final AppController c;
  final Appearance? appearance;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final appearance = widget.appearance ?? Appearance();
  void profile(String id) => widget.c.openPage('profile', id);
  void chat(String id) => widget.c.openPage('chat', id);
  void story(String id) => widget.c.openPage('story', id);
  @override
  Widget build(BuildContext context) {
    final c = widget.c, route = c.routes.lastOrNull;
    final page = route?.page;
    final index = c.storyPlaylist.indexOf(route?.id ?? '');
    if (page == 'story') {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) c.back();
        },
        child: StoryViewer(
          c,
          route!.id!,
          key: ValueKey(route.id),
          onClose: c.back,
          onPrevious: index > 0
              ? () {
                  c.routes.removeLast();
                  story(c.storyPlaylist[index - 1]);
                }
              : null,
          onNext: index >= 0 && index < c.storyPlaylist.length - 1
              ? () {
                  c.routes.removeLast();
                  story(c.storyPlaylist[index + 1]);
                }
              : null,
        ),
      );
    }
    final title = switch (page) {
      'profile' => 'Profile',
      'chat' => 'Messages',
      'edit' => 'Edit profile',
      'friends' => 'Friends',
      'settings' => 'Settings',
      'ownStories' => 'Your Stories',
      'password' => 'Change password',
      'accountAccess' => 'Account access',
      'visibility' => 'Visibility',
      'blocks' => 'Blocked users',
      'problem' => 'Report a problem',
      'guidelines' => 'Community guidelines',
      'privacy' => 'Privacy',
      _ => ['Home', 'Nearby', 'Create Story', 'Messages', 'Profile'][c.tab],
    };
    final child = switch (page) {
      'profile' => PairProfile(c, route!.id!, openChat: chat),
      'chat' => ChatView(
        c,
        route!.id!,
        key: ValueKey(route.id),
        openProfile: profile,
      ),
      'edit' => EditProfileView(c),
      'friends' => FriendsView(c, openProfile: profile),
      'settings' => SettingsView(c, appearance),
      'ownStories' => StoryFeed(
        c,
        openStory: story,
        onlyOwn: true,
        onPlaylist: (ids) => c.storyPlaylist = ids,
      ),
      'password' => PasswordView(c),
      'accountAccess' => Column(
        children: [SafetyAccountPanel(c), ModerationView(c)],
      ),
      'visibility' => VisibilityControls(c),
      'blocks' => BlockedView(c),
      'problem' => const ProblemView(),
      'guidelines' => const InfoView(false),
      'privacy' => const InfoView(true),
      _ => switch (c.tab) {
        0 => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Text(
              'Your world, a little closer.',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 18),
            VisibilityControls(c),
            StoryFeed(
              c,
              openStory: story,
              onCreate: () => c.selectTab(2),
              onPlaylist: (ids) => c.storyPlaylist = ids,
            ),
          ],
        ),
        1 => DiscoveryView(c, openProfile: profile),
        2 => CreateStory(c),
        3 => InboxView(c, openChat: chat, openProfile: profile),
        _ => ProfileView(c),
      },
    };
    return PopScope(
      canPop: c.routes.isEmpty && c.tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) c.back();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: route == null
              ? null
              : IconButton(
                  tooltip: 'Back',
                  onPressed: c.back,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
          title: route == null && c.tab == 0 ? const Brand() : Text(title),
          actions: [
            if (route == null && c.tab == 0) ...[
              IconButton(
                tooltip: 'Friend requests',
                onPressed: () => c.openPage('friends'),
                icon: const Icon(Icons.favorite_border_rounded),
              ),
              IconButton(
                tooltip: 'Open messages',
                onPressed: () => c.selectTab(3),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
              ),
            ],
            if (route == null && c.tab == 4)
              IconButton(
                tooltip: 'Settings',
                onPressed: () => c.openPage('settings'),
                icon: const Icon(Icons.settings_outlined),
              ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Notice(c),
              if (c.busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: page == 'chat'
                    ? child
                    : RefreshIndicator(
                        onRefresh: () async {
                          await c.refresh();
                        },
                        child: SingleChildScrollView(
                          key: PageStorageKey('${c.tab}:$page:${route?.id}'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                          child: child,
                        ),
                      ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: NavigationBar(
            key: const ValueKey('main-navigation'),
            selectedIndex: c.tab,
            onDestinationSelected: c.selectTab,
            height: 76,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              const NavigationDestination(
                icon: Icon(Icons.near_me_outlined),
                selectedIcon: Icon(Icons.near_me_rounded),
                label: 'Nearby',
              ),
              NavigationDestination(
                icon: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
                selectedIcon: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: NearbyDesign.story,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white),
                ),
                label: 'Create',
              ),
              const NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline_rounded),
                selectedIcon: Icon(Icons.chat_bubble_rounded),
                label: 'Messages',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
