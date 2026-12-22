/* Run a program as the child of bwrap: with the default action for the
   signals that the launcher ignores, and ended by SIGTERM if bwrap is killed.  */

#include <signal.h>
#include <stdio.h>
#include <sys/prctl.h>
#include <unistd.h>

int
main (int argc, char **argv)
{
  if (argc < 2)
    return 64;
  signal (SIGINT, SIG_DFL);
  signal (SIGQUIT, SIG_DFL);
  signal (SIGALRM, SIG_DFL);
  prctl (PR_SET_PDEATHSIG, SIGTERM);
  execvp (argv[1], argv + 1);
  perror (argv[1]);
  return 127;
}
