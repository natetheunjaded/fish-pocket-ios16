// stand-in for native/ffmpeg/tool.c when FFmpeg.framework cannot be built.
//
// The real tool.c links FFmpeg's libraries and its patched fftools (see
// scripts/build-ffmpeg.sh) so `ffmpeg` and `ffprobe` run as functions inside the
// app. Building those libraries needs the full Xcode build chain this port was
// made to avoid, so this build registers the same binding and answers every run
// with "not built in" on stderr and exit code 127 — the engine's ffmpeg tool
// then fails the way it would without the binary on PATH, instead of the app
// failing to link.
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

#include "../native/ffmpeg/dsh_ffmpeg.h"

int dsh_ffmpeg_run(long id, int tool, int argc, char **argv, const int fds[3],
                   const volatile int *cancelled) {
  (void)id;
  (void)argc;
  (void)argv;
  (void)cancelled;
  const char *name = tool == DSH_FFPROBE ? "ffprobe" : "ffmpeg";
  char message[192];
  int n = snprintf(message, sizeof message,
                   "%s: this build of the app has no FFmpeg (built without Xcode); "
                   "audio and video transcoding is unavailable\n",
                   name);
  if (fds[2] >= 0 && n > 0) {
    ssize_t ignored = write(fds[2], message, (size_t)n);
    (void)ignored;
  }
  return 127;
}

int dsh_ffmpeg_interrupt(long id, int sig) {
  (void)id;
  (void)sig;
  return 0;
}
