# Input probe

Throwaway code for [Test shortcuts and pasting in a sandboxed app](https://github.com/brzzdev/SimpleDictation/issues/17). Never merge it.

- **DictationProbe** is sandboxed. It watches fn, registers ⌥Space and Escape, pastes, and reads the focused field.
- **ProbeTarget** is the app in front. It logs every key event that reaches it.

Neither logs what is typed. Ordinary keys appear as `other key`.

```sh
TUIST_DEVELOPMENT_TEAM=<team ID> NOTARY_PROFILE=<keychain profile> ./build.sh [build number]
/usr/bin/log show --last 1h --info --style compact --predicate 'subsystem BEGINSWITH "dev.brzz.DictationProbe"'
```
