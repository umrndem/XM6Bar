#pragma once
#import <Foundation/Foundation.h>
#include <signal.h>
#include <time.h>

typedef enum { Start, Disconnected, Connecting, Waiting, Worn, Removed } State;
static const char *label[] = {"", "DISCONNECTED", "CONNECTING", "NO READING", "WORN", "NOT WORN"};
static double now(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1e9; }
#define SNAPSHOT_PORT CFSTR("local.xm6.wear.menu.snapshot")
