## Keep change history out of app text and code comments

App text and code comments help the reader of the product as it is now. They never say what changed, what was removed, why it works differently than before, or what someone will do later. That history belongs in the commit message or the pull request.

- For each new or changed comment and UI string, ask: would this make sense to a reader who never saw the previous version?
- When the answer is no, a reader would misunderstand the text.
- Apply this even when the task file or plan asked for the text.
