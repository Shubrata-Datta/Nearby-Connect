import 'package:material_ui/material_ui.dart';

import '../features/account/account_view.dart';
import '../features/discovery/discovery_view.dart';
import '../features/chat/chat_view.dart';
import '../features/friends/friends_view.dart';
import '../features/stories/story_view.dart';
import '../features/safety/safety_view.dart';
import '../features/profile/avatar_editor.dart';
import 'controller.dart';

class HomeShell extends StatefulWidget {
  const HomeShell(this.c, {super.key});
  final AppController c;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  String? profileId, conversationId, storyId;
  List<String> playlist = [];
  void openProfile(String id) => setState(() {
    profileId = id;
    conversationId = null;
    storyId = null;
  });
  void openChat(String id) => setState(() {
    conversationId = id;
    profileId = null;
    storyId = null;
  });
  void openStory(String id) => setState(() {
    storyId = id;
    profileId = null;
    conversationId = null;
  });
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() {
            tab = v;
            profileId = null;
            conversationId = null;
            storyId = null;
          }),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.near_me_outlined),
              label: 'Nearby',
            ),
            NavigationDestination(
              icon: Icon(Icons.add_circle_outline),
              label: 'Create',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              label: 'Messages',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Profile',
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (profileId != null || conversationId != null || storyId != null) ...[
          TextButton.icon(
            onPressed: () => setState(() {
              profileId = null;
              conversationId = null;
              storyId = null;
            }),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back'),
          ),
          if (profileId != null)
            PairProfile(
              c,
              profileId!,
              key: ValueKey(profileId),
              openChat: openChat,
            )
          else if (conversationId != null)
            ChatView(
              c,
              conversationId!,
              key: ValueKey(conversationId),
              openProfile: openProfile,
            ),
          if (storyId != null)
            StoryViewer(
              c,
              storyId!,
              key: ValueKey(storyId),
              onPrevious: playlist.indexOf(storyId!) > 0
                  ? () => openStory(playlist[playlist.indexOf(storyId!) - 1])
                  : null,
              onNext:
                  playlist.contains(storyId!) &&
                      playlist.indexOf(storyId!) < playlist.length - 1
                  ? () => openStory(playlist[playlist.indexOf(storyId!) + 1])
                  : null,
            ),
        ] else
          switch (tab) {
            0 => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Hello, ${c.me?['display_name'] ?? ''}',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                VisibilityControls(c),
                StoryFeed(
                  c,
                  openStory: openStory,
                  onPlaylist: (ids) => playlist = ids,
                ),
              ],
            ),
            1 => DiscoveryView(c, openProfile: openProfile),
            2 => CreateStory(c),
            3 => InboxView(c, openChat: openChat, openProfile: openProfile),
            _ => Column(
              children: [
                ProfileForm(c),
                AvatarEditor(c),
                FriendsView(c, openProfile: openProfile),
                SafetyAccountPanel(c),
                ModerationView(c),
              ],
            ),
          },
      ],
    );
  }
}
