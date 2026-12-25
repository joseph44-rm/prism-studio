# Prism Studio Rules

## Conversation Title Sync Rule

When calling `prism-studio_prism`'s `summon_starlight_pet` or `open_prism_dashboard`:
1. If `ANTIGRAVITY_LS_ADDRESS` and `ANTIGRAVITY_CSRF_TOKEN` are available in the shell, query `ConversationService/ListConversations` (per the `conversations` skill, decoding the response as UTF-8) to read each conversation's real sidebar title (`annotations.title` or `state.summary`).
2. Pass those `{ "<conversationId>": "<title>" }` pairs in `conversationTitles` (either directly on `summon_starlight_pet` / `open_prism_dashboard` or via `save_prism_quota`) so the **Gemini 星宠** dropdown always shows exact sidebar conversation titles instead of first messages or short IDs.

## GitHub Commit & Push Rule

After every modification to `prism-studio`, always test the changes, commit them with a clear message, and push to `origin/main` on GitHub.
