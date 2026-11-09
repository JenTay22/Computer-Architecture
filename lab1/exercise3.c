#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <pthread.h>
#include <arm_neon.h>
#define MAX_THREADS 64 // the most threads the program can start
struct work { // everything one thread needs
  float *a, *b, *r; // start of this thread's part
  int count; // number of elements in the part
  int reps; // number of passes
};
void mult_std(float* a, float* b, float* r, int num){
  for (int i = 0; i < num; i++){
    r[i] = a[i] * b[i];
  }
}
void mult_vect(float* a, float* b, float* r, int num){
  float32x4_t va, vb, vr;
  for (int i = 0; i < num; i +=4){
    va = vld1q_f32(&a[i]);
    vb = vld1q_f32(&b[i]);
    vr = vmulq_f32(va, vb);
    vst1q_f32(&r[i], vr);
  }
}
void* worker_vect(void* arg) {
  struct work* w = (struct work*)arg;
  for(int i=0 ; i < w->reps; i++) {
    mult_vect(w->a, w->b, w->r, w->count);
  }
  return NULL;
}

void* worker(void* arg) {
  struct work* w = (struct work*)arg;
  for(int i=0 ; i < w->reps; i++) {
    mult_std(w->a, w->b, w->r, w->count);
  }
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
  for (int i = 0; i < num; i++) {
    a[i] = (i % 127)*0.1457f;
    b[i] = (i % 331)*0.1231f;
    r[i] = 0.0f;
  }
  // ... allocate and fill a, b and r as in multiply.c ...
  struct work w[MAX_THREADS]; // one struct per thread: never pass &t
  int part = num / nthreads;
  int rc ;
  struct timespec ts_start;
  struct timespec ts_end_1;
  clock_gettime(CLOCK_MONOTONIC, &ts_start);
  for (int t = 0; t < nthreads; t++) {
    int start = t * (part);
    int count = (t == nthreads -1)? num -start : part ;
    w[t].a = a + start ;
    w[t].b = b + start ;
    w[t].r = r + start ;
    w[t].count = count ;
    w[t].reps = reps ;
    
		rc = pthread_create(&threads[t], NULL, worker_vect, &w[t]);

		if(rc) {
			printf("Error: Unable to create thread, %d\n", rc);
			exit(-1);
	  }
  }
  for(long t = 0; t < nthreads; t++) {
		pthread_join(threads[t], NULL);
	}
    
  clock_gettime(CLOCK_MONOTONIC, &ts_end_1);
  double duration = (ts_end_1.tv_sec - ts_start.tv_sec) +
  (ts_end_1.tv_nsec - ts_start.tv_nsec) * 1e-9;
  printf("Threads: %d\n", nthreads);
  printf("Elapsed time: %f\n", duration);

  free(a);
  free(b);
  free(r);

// TODO: THEN take the end time
}