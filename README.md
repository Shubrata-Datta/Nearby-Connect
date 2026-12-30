# Nearby-Connect

Nearby is an Android-first Flutter private pilot for mutually visible people within about 500 metres, consent-based chats, separate friendships and audience-controlled Stories.

Application code is in `mobile/`. Local Supabase migrations and private media/deletion services are in `supabase/`. Start with [local setup](docs/LOCAL_SETUP.md), [current build evidence](BUILD_STATUS.md), and [privacy/operations](docs/PRIVACY_AND_OPERATIONS.md).

P8 integrates only the owner's linked Supabase staging project. See [cloud and SMTP setup](docs/CLOUD_SETUP.md) and [P8 evidence](evidence/P8.md). Hosted core services and Render photo/video processing pass automated verification, including 95 hosted media checks. Real email delivery and physical two-phone testing remain incomplete. Local development is preserved. No purchase, production operation, Play publication or push to `main` is authorized.
