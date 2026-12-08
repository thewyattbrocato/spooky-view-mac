Score the diff 0 to 3 for engineering quality. Whether it builds and passes tests is measured elsewhere; judge only what the diff shows.

3 = Complete and idiomatic. Every place the app handles the existing kinds/actions is updated (core logic, app UI code, localized strings in both English and Dutch where text is shown), new tests cover the new behaviour including edge cases, it follows the surrounding code style (doc comments, naming, file layout), and there are no unrelated edits.
2 = Correct core change with tests, but misses one secondary place (for example a UI string, the Dutch text, a doc comment) or has minor style drift or a small unrelated edit.
1 = Core change present but thin: no meaningful new tests, or several call sites handled carelessly (for example a placeholder or duplicated string), or noticeable unrelated edits.
0 = Empty diff, wrong behaviour visible in the diff, or the change is mostly unrelated to the task.
