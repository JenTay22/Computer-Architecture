#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <arm_neon.h>
#define MAX_THREADS 64 // the most threads the program can start
struct work { // everything one thread needs
  float *a, *b, *r; // start of this thread's part
  int count; // number of elements in the part
  int reps; // number of passes
};
void* worker(void* arg, int argc, char *argv[]) {
  struct work* w = (struct work*)arg;
  int num = (argc > 1) ? atoi(argv[1]) : 100000000; // array length
  int reps = (argc > 2) ? atoi(argv[2]) : 1; // passes
  // TODO: repeat w->reps times: mult_std(w->a, w->b, w->r, w->count);
  return NULL;
}
// in main: read the settings from the command line, as in multiply.c
int main(int argc, char *argv[]) {
  int nthreads = (argc > 1) ? atoi(argv[1]) : 6; // number of threads
  pthread_t threads[nthreads];
  int num = (argc > 2) ? atoi(argv[2]) : 100000000; // array length
  int reps = (argc > 3) ? atoi(argv[3]) : 1; // passes
  float *a = (float*)aligned_alloc(16, num*sizeof(float));
  float *b = (float*)aligned_alloc(16, num*sizeof(float));
  float *r = (float*)aligned_alloc(16, num*sizeof(float));
  // ... allocate and fill a, b and r as in multiply.c ...
  pthread_t th[MAX_THREADS];
  struct work w[MAX_THREADS]; // one struct per thread: never pass &t
  int part = num / nthreads;
  int rc ;
  for (long t = 0; t < nthreads; t++) {
		printf("Creating thread %ld\n", t);
		rc = pthread_create(&threads[t], NULL, worker, &w[t]);
		if(rc) {
			printf("Error: Unable to create thread, %d\n", rc);
			exit(-1);
	  }
  // TODO: fill in w[t] (the last thread also takes the rest)
  // TODO: pthread_create(&th[t], NULL, worker, &w[t]);
  }
  for(long t = 0; t < nthreads; t++) {
		pthread_join(threads[t], NULL);
	}
// TODO: THEN take the end time
}