# Global rules

- Don't pipe a command into `cat` (`… | cat`) to avoid a pager: `PAGER` and `GIT_PAGER` are already `cat` in this environment. A gratuitous pipeline makes each approval prompt judge, and offer to always allow, the `cat` instead of the command you ran.
