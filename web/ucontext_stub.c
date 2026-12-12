/* Spinel's Fiber runtime links getcontext & co.; wasm has none and this intro uses no Fiber. */
#include <stdlib.h>
int getcontext(void *u){abort();} void makecontext(void *u, void (*f)(void), int n, ...){abort();} int swapcontext(void *a, const void *b){abort();}
