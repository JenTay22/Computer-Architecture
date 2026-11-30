#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>

typedef unsigned int hist_t ;


__global__ void plotHistogramKernel(uchar4* image, hist_t* histogram, int width, int height, int max_freq){
  int index = blockIdx.x * blockDim.x + threadIdx.x;
  uchar4 white_pixel = make_uchar4(255, 255, 255, 255);
  uchar4 black_pixel = make_uchar4(0, 0, 0, 255);
  if (index < 256){
    int freq = histogram[index] * 256 / max_freq;
    for (int i = 0; i < 256; i++){
      int row = height - i - 1;
      float alpha = 0.5f ;
      int pixel = row * width + 2*index ;
      uchar4 original = image[pixel] ;
      if (i <= freq){
        image[pixel] = white_pixel;
        image[pixel + 1] = white_pixel ;
      } else {
        image[pixel].x = alpha * black_pixel.x + alpha * original.x ;
        image[pixel].y = alpha * black_pixel.y + alpha * original.y ;
        image[pixel].z = alpha * black_pixel.z + alpha * original.z ;
        image[pixel + 1].x = alpha * black_pixel.x + alpha * original.x ;
        image[pixel + 1].y = alpha * black_pixel.y + alpha * original.y ;
        image[pixel + 1].z = alpha * black_pixel.z + alpha * original.z ;

      }
    }
  }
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

__global__ void calcHistogramKernel(uchar4* image, hist_t* histogram, int width, int height ){
  __shared__ hist_t histo_local[256];
  int binIndex = threadIdx.y * blockDim.x + threadIdx.x ;
  if(binIndex < 256){
    histo_local[binIndex] = 0 ;
  }
  __syncthreads();
  int col = blockIdx.x * blockDim.x + threadIdx.x ;
  int row = blockIdx.y * blockDim.y + threadIdx.y;
  if(row < height && col < width){
    int i = row * width + col ;
    atomicAdd(&histo_local[image[i].x], 1);
  }
  __syncthreads();
  if(binIndex < 256){
    atomicAdd(&histogram[binIndex], histo_local[binIndex]);
  }
}

int main( int argc, char** argv ){
  // create input/output streams
  videoSource* input = videoSource::Create(argc, argv, ARG_POSITION(0));
  videoOutput* output = videoOutput::Create(argc, argv, ARG_POSITION(1));
  videoOutput* greyOut = videoOutput::Create("display://0");
  uchar4* outputGrey = NULL ;
  uchar4* greyDevice = NULL ;
  hist_t histogram[256] ;
  hist_t* d_histogram ;
  cudaMalloc(&d_histogram, 256 * sizeof(hist_t));
  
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
    if(outputGrey == NULL){
      cudaHostAlloc((void**)&outputGrey, width * height * sizeof(uchar4), cudaHostAllocMapped);
      cudaHostGetDevicePointer((void**)&greyDevice, outputGrey, 0);
    }
    
    dim3 DimBlock(32, 32) ;
    dim3 DimGrid((width + 31)/32, (height + 31)/32);

    rgb2greyKernel<<<DimGrid, DimBlock>>>(image, greyDevice, width, height);
    cudaMemset(d_histogram, 0, 256 *sizeof(hist_t));
    calcHistogramKernel<<< DimGrid, DimBlock>>>(greyDevice, d_histogram, width, height);
    cudaMemcpy(histogram, d_histogram, 256 * sizeof(hist_t), cudaMemcpyDeviceToHost);
    unsigned int sum = 0 ;
    for(int i = 0 ; i < 256 ; i++){
      sum += histogram[i] ;
    }
    plotHistogramKernel<<<1, 256>>>(image, d_histogram, width, height, 20000);
    if ( output != NULL ) {
      output->Render(image, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer (%ux%u) | %0.1f FPS | Sum:%u ", input->GetWidth(),
      input->GetHeight(), output->GetFrameRate(), sum);
      output->SetStatus(str);
      if (!output->IsStreaming()) // check if the user quit
        break;
    }
    if ( greyOut != NULL ) {
      greyOut->Render(outputGrey, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer Grey (%ux%u) | %0.1f FPS | Sum:%u ", input->GetWidth(),
      input->GetHeight(), greyOut->GetFrameRate(), sum);
      greyOut->SetStatus(str);
      if (!greyOut->IsStreaming()) // check if the user quit
        break;
    }
  }
  cudaDeviceSynchronize();
  cudaFreeHost(outputGrey);
  cudaFree(d_histogram);
}


