# SimpleDictation

A native Mac app that turns speech into text in whatever app is in front, built to replace Handy for its owner.

## Language

**Dictation**:
One go at speaking, from starting until its text is inserted or copied, or until it is cancelled.
_Avoid_: Recording, session, transcription

**Held Dictation**:
A **Dictation** stopped by a failure, quit, or crash before its text was inserted or copied, with its audio kept until a retry works or the user deletes it.
_Avoid_: Failed dictation, pending dictation, saved recording

**Transcript**:
The words the speech model heard in a **Dictation**, before anything changes them.
_Avoid_: Output, raw text, result

**Rules**:
The fixed steps every **Transcript** goes through, such as British spelling and removing filler words, without a language model.
_Avoid_: Clean-Up, formatting, post-processing

**Clean-Up**:
A language model tidying a **Transcript** without changing what it says.
_Avoid_: Enhancement, post-processing, rewriting

**Vocabulary**:
The user's own list of names and terms that a **Dictation** should get right.
_Avoid_: Custom words, dictionary

**Heard As**:
A spelling the speech model writes instead of a name or term in the **Vocabulary**, added by the user so that it is always corrected.
_Avoid_: Alias, replacement, sounds like

**Pill**:
The small floating display that shows how a **Dictation** is going, or why one couldn't start.
_Avoid_: HUD, indicator, overlay

**Hold Shortcut**:
The shortcut that starts a **Dictation** when pressed, and ends the speaking when released.
_Avoid_: Push-to-talk

**Toggle Shortcut**:
The shortcut that starts a **Dictation** when pressed, and ends the speaking when pressed again.
_Avoid_: Hands-free mode, lock

**Setup**:
The window that gets the app ready for a **Dictation**, and shows what is still missing.
_Avoid_: First run, onboarding, welcome
