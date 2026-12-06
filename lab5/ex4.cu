#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>

#define cudaCheckError(ans) { cudaAssert((ans), __FILE__, __LINE__); }

inline void cudaAssert(cudaError_t code, const char *file, int line, bool abort=true) {
  if (code != cudaSuccess){
    fprintf(stderr,"CUDA Error: %s at %s:%d\n", cudaGetErrorString(code), file,
    line);
    if (abort) exit(code);
  }
}

__global__ void reduceMax(uchar4* gray, int* output, int n){
  extern __shared__ int combinedMax[];
  unsigned int tid = threadIdx.x;
  unsigned int start = 2*blockIdx.x*blockDim.x;
  unsigned int i = tid + start ;
  unsigned int j = tid + blockDim.x + start ;
  combinedMax[tid] = 0 ;

  if (i < n){
    combinedMax[tid] = gray[i].x;
  }
  if (j < n) {
    combinedMax[tid] = max(combinedMax[tid], gray[j].x);
  }
        
  for (unsigned int stride = blockDim.x / 2; stride > 0; stride >>= 1) {
    __syncthreads();
    if (tid < stride)
      combinedMax[tid] = max(combinedMax[tid], combinedMax[tid + stride]);
  }
  __syncthreads();
  if (tid == 0)
    output[blockIdx.x] = combinedMax[0];
}

__global__ void reduceMin(uchar4* gray, int* output, int n){
  extern __shared__ int combinedMin[];
  unsigned int tid = threadIdx.x;
  unsigned int start = 2*blockIdx.x*blockDim.x;
  unsigned int i = tid + start ;
  unsigned int j = tid + blockDim.x + start ;
  combinedMin[tid] = 255 ;
  
  if (i < n){
    combinedMin[tid] = gray[i].x;
  }
  if (j < n) {
    combinedMin[tid] = min(combinedMin[tid], gray[j].x);
  }

  for (unsigned int stride = blockDim.x / 2; stride > 0; stride >>= 1) {
    __syncthreads();
    if (tid < stride)
      combinedMin[tid] = min(combinedMin[tid], combinedMin[tid + stride]);
  }
  __syncthreads();
  if (tid == 0)
    output[blockIdx.x] = combinedMin[0];
}

__global__ void reduceSum(uchar4* gray, int* output, int n){
  extern __shared__ int combinedSum[];
  unsigned int tid = threadIdx.x;
  unsigned int start = 2*blockIdx.x*blockDim.x;
  unsigned int i = start + tid;
  unsigned int j = start + blockDim.x + tid;
  combinedSum[tid] = 0 ;

  if (i < n) {
    combinedSum[tid] += gray[i].x;
  }
  if (j < n) {
    combinedSum[tid] += gray[j].x;
  }
    
  for (unsigned int stride = blockDim.x / 2; stride > 0; stride >>= 1) {
    __syncthreads();
    if (tid < stride)
      combinedSum[tid] += combinedSum[tid + stride];
  }
  __syncthreads();
  if (tid == 0)
    output[blockIdx.x] = combinedSum[0];
}

__global__ void rgb2greyKernel(uchar4* image, uchar4* output, int width, int height ){
  int col = blockIdx.x * blockDim.x + threadIdx.x ;
  int row = blockIdx.y * blockDim.y + threadIdx.y;
  if(row < height && col < width){
    int i = row * width + col ;
    float grey = 0.299f*image[i].x + 0.587f*image[i].y + 0.114f*image[i].z ;
    output[i].x = grey ;
    output[i].y  = grey ;
    output[i].z  = grey ;
    output[i].w = 128 ;
  }
}

int main( int argc, char** argv ){
  int blocks = 0 ;
  const int threadsPerBlock = 512;
  const int smemSize = threadsPerBlock * sizeof(int);

  // create input/output streams
  videoSource* input = videoSource::Create(argc, argv, ARG_POSITION(0));
  videoOutput* output = videoOutput::Create(argc, argv, ARG_POSITION(1));
  videoOutput* greyOut = videoOutput::Create("display://0");
  uchar4* outputGrey = NULL ;
  uchar4* greyDevice = NULL ; 
  int *resultMax = NULL ;
  int *resultMin = NULL ;
  int *resultSum = NULL ;
  int *d_resultMax = NULL ;
  int *d_resultMin = NULL ;
  int *d_resultSum = NULL ;

  
  if ( !input )
    return 0;
  // capture/display loop
  while (true){
    uchar4* image = NULL; // can be uchar3, uchar4, float3, float4
    int status = 0; // see videoSource::Status
    if ( !input->Capture(&image, 1000, &status) ) {
      if (status == videoSource::TIMEOUT)
        continue;
      break; // EOS
    } 
    int height = input->GetHeight();
    int width = input->GetWidth();
    const int num = width * height;
    if(outputGrey == NULL){
      blocks = (num + 2 * threadsPerBlock - 1) / (2 * threadsPerBlock);
      resultMax = (int *)malloc(blocks * sizeof(int));
      resultMin = (int *)malloc(blocks * sizeof(int));
      resultSum = (int *)malloc(blocks * sizeof(int));
      cudaHostAlloc((void**)&outputGrey, width * height * sizeof(uchar4), cudaHostAllocMapped);
      cudaHostGetDevicePointer((void**)&greyDevice, outputGrey, 0);

      cudaMalloc((void**)&d_resultMax, blocks * sizeof(int));
      cudaMalloc((void**)&d_resultMin, blocks * sizeof(int));
      cudaMalloc((void**)&d_resultSum, blocks * sizeof(int));
    }
    
    dim3 DimBlock(32, 8) ;
    dim3 DimGrid((width + 31)/32, (height + 7)/8);
    rgb2greyKernel<<<DimGrid, DimBlock>>>(image, greyDevice, width, height);

    // Launch the reduction kernel
    reduceMax<<<blocks, threadsPerBlock, smemSize>>>(greyDevice, d_resultMax, num);
    reduceMin<<<blocks, threadsPerBlock, smemSize>>>(greyDevice, d_resultMin, num);
    reduceSum<<<blocks, threadsPerBlock, smemSize>>>(greyDevice, d_resultSum, num);

    cudaCheckError(cudaMemcpy(resultMax, d_resultMax, blocks * sizeof(int), cudaMemcpyDeviceToHost));
    cudaCheckError(cudaMemcpy(resultMin, d_resultMin, blocks * sizeof(int), cudaMemcpyDeviceToHost));
    cudaCheckError(cudaMemcpy(resultSum, d_resultSum, blocks * sizeof(int), cudaMemcpyDeviceToHost));
    cudaCheckError(cudaGetLastError());
    // Complete the reduction on the CPU
    int maxNum = 0;
    int minNum = 255;
    unsigned int sum = 0;

    for (int i = 0; i < blocks; i++) {
        maxNum = max(maxNum, resultMax[i]);
        minNum = min(minNum, resultMin[i]);
        sum += resultSum[i];
    }
    float mean = (float)sum / num;
  
    if ( output != NULL ) {
      output->Render(image, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer (%ux%u) | %0.1f FPS | Max:%u | Min:%u | Mean:%.2f ", input->GetWidth(),
      input->GetHeight(), output->GetFrameRate(), maxNum, minNum, mean);
      output->SetStatus(str);
      if (!output->IsStreaming()) // check if the user quit
        break;
    }
    if ( greyOut != NULL ) {
      greyOut->Render(outputGrey, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer Grey (%ux%u) | %0.1f FPS | Max:%d | Min:%d | Mean:%.2f ", input->GetWidth(),
      input->GetHeight(), greyOut->GetFrameRate(), maxNum, minNum, mean);
      greyOut->SetStatus(str);
      if (!greyOut->IsStreaming()) // check if the user quit
        break;
    }
  }
  cudaDeviceSynchronize();
  cudaFreeHost(outputGrey);
}